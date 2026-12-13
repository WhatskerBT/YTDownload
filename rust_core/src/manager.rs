use crate::config;
use crate::engine::{self, CREATE_NO_WINDOW};
use crate::models::{AppSettings, DownloadTask, EngineStatus, TaskStatus};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::process::Stdio;
use std::sync::{Arc, Mutex, RwLock};
use std::time::{SystemTime, UNIX_EPOCH};
use tokio::io::{AsyncBufReadExt, BufReader};
use tokio::process::Command;
use tokio::runtime::Runtime;
use tokio::sync::{oneshot, Semaphore};
use uuid::Uuid;

#[cfg(windows)]
struct JobObject(usize);

#[cfg(windows)]
impl JobObject {
    fn new() -> Option<Self> {
        use std::mem::{size_of, zeroed};
        use windows_sys::Win32::System::JobObjects::{
            CreateJobObjectW, JobObjectExtendedLimitInformation, SetInformationJobObject,
            JOBOBJECT_EXTENDED_LIMIT_INFORMATION, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
        };
        unsafe {
            let handle = CreateJobObjectW(std::ptr::null(), std::ptr::null());
            if handle.is_null() {
                return None;
            }
            let mut info: JOBOBJECT_EXTENDED_LIMIT_INFORMATION = zeroed();
            info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            SetInformationJobObject(
                handle,
                JobObjectExtendedLimitInformation,
                &info as *const _ as *const _,
                size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
            );
            Some(Self(handle as usize))
        }
    }

    fn assign(&self, process_handle: std::os::windows::io::RawHandle) {
        use windows_sys::Win32::Foundation::HANDLE;
        use windows_sys::Win32::System::JobObjects::AssignProcessToJobObject;
        unsafe {
            let _ = AssignProcessToJobObject(self.0 as HANDLE, process_handle as HANDLE);
        }
    }
}

#[cfg(windows)]
impl Drop for JobObject {
    fn drop(&mut self) {
        use windows_sys::Win32::Foundation::{CloseHandle, HANDLE};
        unsafe {
            let _ = CloseHandle(self.0 as HANDLE);
        }
    }
}

pub struct DownloadManager {
    runtime: Runtime,
    exe_dir: PathBuf,
    settings: Arc<RwLock<AppSettings>>,
    tasks: Arc<Mutex<Vec<DownloadTask>>>,
    cancel_senders: Arc<Mutex<HashMap<String, oneshot::Sender<()>>>>,
    semaphore: Arc<RwLock<Arc<Semaphore>>>,
    #[cfg(windows)]
    job: Option<Arc<JobObject>>,
}

impl DownloadManager {
    pub fn new(exe_dir: PathBuf) -> Result<Self, String> {
        let runtime = tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .worker_threads(4)
            .build()
            .map_err(|e| format!("Failed to build Tokio runtime: {e}"))?;

        // Clean any stale temp files from previous crashed sessions
        let _ = fs::remove_dir_all(config::temp_root_dir(&exe_dir));

        let settings = config::load_settings(&exe_dir);
        let permits = settings.max_concurrent_downloads.clamp(1, 6) as usize;

        Ok(Self {
            runtime,
            exe_dir,
            settings: Arc::new(RwLock::new(settings)),
            tasks: Arc::new(Mutex::new(Vec::new())),
            cancel_senders: Arc::new(Mutex::new(HashMap::new())),
            semaphore: Arc::new(RwLock::new(Arc::new(Semaphore::new(permits)))),
            #[cfg(windows)]
            job: JobObject::new().map(Arc::new),
        })
    }

    pub fn get_settings(&self) -> AppSettings {
        self.settings.read().unwrap().clone()
    }

    pub fn save_settings(&self, new_settings: AppSettings) -> Result<(), String> {
        let normalized = new_settings.normalized();
        let new_permits = normalized.max_concurrent_downloads.clamp(1, 6) as usize;
        let old_permits = self
            .settings
            .read()
            .unwrap()
            .max_concurrent_downloads
            .clamp(1, 6) as usize;

        config::save_settings(&self.exe_dir, &normalized)?;
        *self.settings.write().unwrap() = normalized;

        if new_permits != old_permits {
            *self.semaphore.write().unwrap() = Arc::new(Semaphore::new(new_permits));
        }
        Ok(())
    }

    pub fn get_engine_status(&self) -> EngineStatus {
        engine::get_engine_status(&self.exe_dir)
    }

    pub fn expand_url(&self, url: &str) -> Vec<String> {
        engine::expand_url(url, &self.exe_dir)
    }

    pub fn enqueue(&self, url: String, save_dir: String) -> String {
        let id = Uuid::new_v4().to_string();
        let created_at = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0);

        let clean_dir = if save_dir.trim().is_empty() {
            self.settings.read().unwrap().default_save_dir.clone()
        } else {
            save_dir.trim().to_string()
        };

        let task = DownloadTask::new(id.clone(), url.trim().to_string(), clean_dir.clone(), created_at);

        {
            let mut tasks = self.tasks.lock().unwrap();
            // Insert newest at the top for fast visibility
            tasks.insert(0, task);
        }

        // Persist last_save_dir silently if valid
        if !clean_dir.is_empty() {
            let mut should_save = false;
            let mut updated = self.settings.read().unwrap().clone();
            if updated.last_save_dir != clean_dir {
                updated.last_save_dir = clean_dir;
                should_save = true;
            }
            if should_save {
                let _ = config::save_settings(&self.exe_dir, &updated);
                *self.settings.write().unwrap() = updated;
            }
        }

        self.spawn_task(id.clone());
        id
    }

    fn spawn_task(&self, id: String) {
        let (tx, rx) = oneshot::channel::<()>();
        {
            let mut senders = self.cancel_senders.lock().unwrap();
            senders.insert(id.clone(), tx);
        }

        let tasks = Arc::clone(&self.tasks);
        let cancel_senders = Arc::clone(&self.cancel_senders);
        let settings_lock = Arc::clone(&self.settings);
        let semaphore_lock = Arc::clone(&self.semaphore);
        let exe_dir = self.exe_dir.clone();
        #[cfg(windows)]
        let job = self.job.clone();

        self.runtime.spawn(async move {
            run_download_job(
                id,
                rx,
                tasks,
                cancel_senders,
                settings_lock,
                semaphore_lock,
                exe_dir,
                #[cfg(windows)]
                job,
            )
            .await;
        });
    }

    pub fn shutdown_all(&self) {
        let senders: Vec<oneshot::Sender<()>> = {
            let mut guard = self.cancel_senders.lock().unwrap();
            guard.drain().map(|(_, tx)| tx).collect()
        };
        for tx in senders {
            let _ = tx.send(());
        }
        let _ = fs::remove_dir_all(config::temp_root_dir(&self.exe_dir));
    }

    pub fn cancel_task(&self, id: &str) -> bool {
        let tx = self.cancel_senders.lock().unwrap().remove(id);
        let mut updated = false;
        if let Some(sender) = tx {
            let _ = sender.send(());
            updated = true;
        }
        let mut tasks = self.tasks.lock().unwrap();
        if let Some(t) = tasks.iter_mut().find(|t| t.id == id) {
            if matches!(
                t.status,
                TaskStatus::Queued | TaskStatus::Fetching | TaskStatus::Downloading | TaskStatus::Merging
            ) {
                t.status = TaskStatus::Cancelled;
                t.speed.clear();
                t.eta.clear();
                updated = true;
            }
        }
        updated
    }

    pub fn retry_task(&self, id: &str) -> bool {
        let found = {
            let mut tasks = self.tasks.lock().unwrap();
            if let Some(t) = tasks.iter_mut().find(|t| t.id == id) {
                if matches!(t.status, TaskStatus::Failed | TaskStatus::Cancelled) {
                    t.status = TaskStatus::Queued;
                    t.progress = 0.0;
                    t.speed.clear();
                    t.eta.clear();
                    t.error = None;
                    true
                } else {
                    false
                }
            } else {
                false
            }
        };

        if found {
            self.spawn_task(id.to_string());
        }
        found
    }

    pub fn remove_task(&self, id: &str) -> bool {
        self.cancel_task(id);
        let mut tasks = self.tasks.lock().unwrap();
        let before = tasks.len();
        tasks.retain(|t| t.id != id);
        tasks.len() != before
    }

    pub fn clear_completed(&self) -> usize {
        let mut tasks = self.tasks.lock().unwrap();
        let before = tasks.len();
        tasks.retain(|t| {
            !matches!(
                t.status,
                TaskStatus::Completed | TaskStatus::Cancelled | TaskStatus::Failed
            )
        });
        before - tasks.len()
    }

    pub fn snapshot_json(&self) -> String {
        let tasks = self.tasks.lock().unwrap();
        serde_json::to_string(&*tasks).unwrap_or_else(|_| "[]".to_string())
    }
}

async fn run_download_job(
    id: String,
    mut cancel_rx: oneshot::Receiver<()>,
    tasks: Arc<Mutex<Vec<DownloadTask>>>,
    cancel_senders: Arc<Mutex<HashMap<String, oneshot::Sender<()>>>>,
    settings_lock: Arc<RwLock<AppSettings>>,
    semaphore_lock: Arc<RwLock<Arc<Semaphore>>>,
    exe_dir: PathBuf,
    #[cfg(windows)] job: Option<Arc<JobObject>>,
) {
    let semaphore = semaphore_lock.read().unwrap().clone();
    let permit = tokio::select! {
        res = semaphore.acquire_owned() => {
            match res {
                Ok(p) => p,
                Err(_) => return,
            }
        }
        _ = &mut cancel_rx => {
            mark_cancelled(&tasks, &id);
            return;
        }
    };

    let (url, save_dir) = {
        let mut guard = tasks.lock().unwrap();
        let Some(t) = guard.iter_mut().find(|t| t.id == id) else {
            return;
        };
        if t.status == TaskStatus::Cancelled {
            return;
        }
        t.status = TaskStatus::Fetching;
        t.error = None;
        (t.url.clone(), t.save_dir.clone())
    };

    if let Err(e) = fs::create_dir_all(&save_dir) {
        mark_failed(&tasks, &id, format!("Не вдалося створити папку: {e}"));
        cancel_senders.lock().unwrap().remove(&id);
        drop(permit);
        return;
    }

    let yt_dlp = engine::find_binary("yt-dlp.exe", &exe_dir)
        .or_else(|| engine::find_binary("yt-dlp", &exe_dir));
    let Some(yt_dlp_path) = yt_dlp else {
        mark_failed(
            &tasks,
            &id,
            "Не знайдено yt-dlp.exe у папці bin або PATH".to_string(),
        );
        cancel_senders.lock().unwrap().remove(&id);
        drop(permit);
        return;
    };

    let ffmpeg_path = engine::find_binary("ffmpeg.exe", &exe_dir)
        .or_else(|| engine::find_binary("ffmpeg", &exe_dir));
    let aria2_path = engine::find_binary("aria2c.exe", &exe_dir)
        .or_else(|| engine::find_binary("aria2c", &exe_dir));
    let js_runtime = engine::find_js_runtime(&exe_dir);

    // Stage downloads and ffmpeg merge inside app's own .tmp dir (on fast install drive, no system temp clutter)
    let temp_root = config::temp_root_dir(&exe_dir);
    let task_temp_dir = temp_root.join(&id);
    let _ = fs::create_dir_all(&task_temp_dir);
    let temp_dir_str = task_temp_dir.to_string_lossy().to_string();

    let settings_snapshot = settings_lock.read().unwrap().clone();
    let args = engine::build_ytdlp_args(
        &url,
        &save_dir,
        &temp_dir_str,
        &settings_snapshot,
        ffmpeg_path.as_deref(),
        js_runtime.as_deref(),
        aria2_path.is_some(),
    );

    let mut cmd = Command::new(&yt_dlp_path);
    cmd.args(&args)
        .env("PYTHONUTF8", "1")
        .env("PYTHONIOENCODING", "utf-8")
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());

    if let Some(bin_dir) = aria2_path.as_ref().and_then(|p| p.parent()) {
        let current_path = std::env::var_os("PATH").unwrap_or_default();
        let mut paths = vec![bin_dir.to_path_buf()];
        paths.extend(std::env::split_paths(&current_path));
        if let Ok(joined) = std::env::join_paths(paths) {
            cmd.env("PATH", joined);
        }
    }
    #[cfg(windows)]
    cmd.creation_flags(CREATE_NO_WINDOW);

    let mut child = match cmd.spawn() {
        Ok(c) => c,
        Err(e) => {
            mark_failed(&tasks, &id, format!("Помилка запуску yt-dlp: {e}"));
            cancel_senders.lock().unwrap().remove(&id);
            drop(permit);
            return;
        }
    };

    #[cfg(windows)]
    if let (Some(ref job_obj), Some(raw_handle)) = (&job, child.raw_handle()) {
        job_obj.assign(raw_handle);
    }

    let stdout = child.stdout.take();
    let stderr = child.stderr.take();

    let tasks_out = Arc::clone(&tasks);
    let id_out = id.clone();
    let stdout_handle = tokio::spawn(async move {
        if let Some(out) = stdout {
            let mut reader = BufReader::new(out);
            let mut buf = Vec::with_capacity(512);
            loop {
                buf.clear();
                match reader.read_until(b'\n', &mut buf).await {
                    Ok(0) => break,
                    Ok(_) => {
                        let decoded = engine::decode_process_line(&buf);
                        let mut guard = tasks_out.lock().unwrap();
                        if let Some(t) = guard.iter_mut().find(|t| t.id == id_out) {
                            for part in decoded.split('\r') {
                                if !part.trim().is_empty() {
                                    engine::parse_output_line(part, t);
                                }
                            }
                        }
                    }
                    Err(_) => break,
                }
            }
        }
    });

    let last_error_lines: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(Vec::new()));
    let err_buf = Arc::clone(&last_error_lines);
    let tasks_err = Arc::clone(&tasks);
    let id_err = id.clone();
    let stderr_handle = tokio::spawn(async move {
        if let Some(err) = stderr {
            let mut reader = BufReader::new(err);
            let mut buf = Vec::with_capacity(512);
            loop {
                buf.clear();
                match reader.read_until(b'\n', &mut buf).await {
                    Ok(0) => break,
                    Ok(_) => {
                        let decoded = engine::decode_process_line(&buf);
                        for part in decoded.split('\r') {
                            let trimmed = part.trim().to_string();
                            if !trimmed.is_empty() {
                                {
                                    let mut guard = tasks_err.lock().unwrap();
                                    if let Some(t) = guard.iter_mut().find(|t| t.id == id_err) {
                                        engine::parse_output_line(&trimmed, t);
                                    }
                                }
                                let mut err_vec = err_buf.lock().unwrap();
                                err_vec.push(trimmed);
                                if err_vec.len() > 10 {
                                    err_vec.remove(0);
                                }
                            }
                        }
                    }
                    Err(_) => break,
                }
            }
        }
    });

    let outcome = tokio::select! {
        status = child.wait() => {
            Some(status)
        }
        _ = &mut cancel_rx => {
            let _ = child.kill().await;
            None
        }
    };

    let _ = tokio::time::timeout(std::time::Duration::from_secs(2), stdout_handle).await;
    let _ = tokio::time::timeout(std::time::Duration::from_secs(2), stderr_handle).await;
    let _ = fs::remove_dir_all(&task_temp_dir);
    let _ = fs::remove_dir(&temp_root);
    cancel_senders.lock().unwrap().remove(&id);
    drop(permit);

    match outcome {
        None => {
            mark_cancelled(&tasks, &id);
        }
        Some(Ok(exit)) if exit.success() => {
            let mut guard = tasks.lock().unwrap();
            if let Some(t) = guard.iter_mut().find(|t| t.id == id) {
                if t.status != TaskStatus::Cancelled {
                    t.status = TaskStatus::Completed;
                    t.progress = 100.0;
                    t.speed.clear();
                    t.eta.clear();
                }
            }
        }
        Some(Ok(exit)) => {
            let err_lines = last_error_lines.lock().unwrap();
            let err_msg = err_lines
                .iter()
                .rev()
                .find(|l| l.contains("ERROR:"))
                .cloned()
                .or_else(|| err_lines.last().cloned())
                .unwrap_or_else(|| format!("yt-dlp завершився з кодом {}", exit.code().unwrap_or(-1)));
            mark_failed(&tasks, &id, err_msg);
        }
        Some(Err(e)) => {
            mark_failed(&tasks, &id, format!("Помилка процесу: {e}"));
        }
    }
}

fn mark_cancelled(tasks: &Arc<Mutex<Vec<DownloadTask>>>, id: &str) {
    let mut guard = tasks.lock().unwrap();
    if let Some(t) = guard.iter_mut().find(|t| t.id == id) {
        t.status = TaskStatus::Cancelled;
        t.speed.clear();
        t.eta.clear();
    }
}

fn mark_failed(tasks: &Arc<Mutex<Vec<DownloadTask>>>, id: &str, msg: String) {
    let mut guard = tasks.lock().unwrap();
    if let Some(t) = guard.iter_mut().find(|t| t.id == id) {
        if t.status != TaskStatus::Cancelled {
            t.status = TaskStatus::Failed;
            t.speed.clear();
            t.eta.clear();
            t.error = Some(msg);
        }
    }
}
