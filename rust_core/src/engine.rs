use crate::models::{AppSettings, DownloadTask, EngineStatus, TaskStatus};
use std::env;
use std::path::{Path, PathBuf};
use std::process::Command as StdCommand;

#[cfg(windows)]
use std::os::windows::process::CommandExt;

#[cfg(windows)]
pub const CREATE_NO_WINDOW: u32 = 0x08000000;

pub fn find_binary(name: &str, exe_dir: &Path) -> Option<PathBuf> {
    let mut candidates = Vec::new();
    candidates.push(exe_dir.join("bin").join(name));
    candidates.push(exe_dir.join(name));

    // Walk up a few parent directories (helps during `flutter run` or tests from nested build dirs)
    let mut current = exe_dir.to_path_buf();
    for _ in 0..6 {
        if let Some(parent) = current.parent() {
            candidates.push(parent.join("bin").join(name));
            current = parent.to_path_buf();
        } else {
            break;
        }
    }

    if let Ok(cwd) = env::current_dir() {
        candidates.push(cwd.join("bin").join(name));
        if let Some(parent) = cwd.parent() {
            candidates.push(parent.join("bin").join(name));
        }
    }

    for candidate in candidates {
        if candidate.is_file() {
            return Some(candidate);
        }
    }

    // Fallback to PATH
    if let Ok(path_var) = env::var("PATH") {
        for dir in env::split_paths(&path_var) {
            let full = dir.join(name);
            if full.is_file() {
                return Some(full);
            }
        }
    }

    None
}

pub fn get_engine_status(exe_dir: &Path) -> EngineStatus {
    let yt_dlp = find_binary("yt-dlp.exe", exe_dir).or_else(|| find_binary("yt-dlp", exe_dir));
    let ffmpeg = find_binary("ffmpeg.exe", exe_dir).or_else(|| find_binary("ffmpeg", exe_dir));

    let yt_dlp_version = yt_dlp.as_ref().and_then(|path| {
        let mut cmd = StdCommand::new(path);
        cmd.arg("--version")
            .env("PYTHONUTF8", "1")
            .env("PYTHONIOENCODING", "utf-8");
        #[cfg(windows)]
        cmd.creation_flags(CREATE_NO_WINDOW);
        cmd.output().ok().and_then(|out| {
            if out.status.success() {
                let v = String::from_utf8_lossy(&out.stdout).trim().to_string();
                if v.is_empty() {
                    None
                } else {
                    Some(v)
                }
            } else {
                None
            }
        })
    });

    EngineStatus {
        ready: yt_dlp.is_some(),
        yt_dlp_path: yt_dlp.map(|p| p.to_string_lossy().to_string()),
        yt_dlp_version,
        ffmpeg_path: ffmpeg.map(|p| p.to_string_lossy().to_string()),
    }
}

pub fn find_js_runtime(exe_dir: &Path) -> Option<String> {
    if let Some(deno) = find_binary("deno.exe", exe_dir).or_else(|| find_binary("deno", exe_dir)) {
        return Some(format!("deno:{}", deno.to_string_lossy()));
    }
    if let Some(node) = find_binary("node.exe", exe_dir).or_else(|| find_binary("node", exe_dir)) {
        return Some(format!("node:{}", node.to_string_lossy()));
    }
    None
}

pub fn decode_process_line(bytes: &[u8]) -> String {
    if let Ok(s) = std::str::from_utf8(bytes) {
        return s.to_string();
    }
    #[cfg(windows)]
    {
        use windows_sys::Win32::Globalization::{MultiByteToWideChar, CP_ACP};
        if !bytes.is_empty() {
            unsafe {
                let needed = MultiByteToWideChar(
                    CP_ACP,
                    0,
                    bytes.as_ptr(),
                    bytes.len() as i32,
                    std::ptr::null_mut(),
                    0,
                );
                if needed > 0 {
                    let mut wide = vec![0u16; needed as usize];
                    let written = MultiByteToWideChar(
                        CP_ACP,
                        0,
                        bytes.as_ptr(),
                        bytes.len() as i32,
                        wide.as_mut_ptr(),
                        needed,
                    );
                    if written > 0 {
                        wide.truncate(written as usize);
                        return String::from_utf16_lossy(&wide);
                    }
                }
            }
        }
    }
    String::from_utf8_lossy(bytes).into_owned()
}

pub fn build_ytdlp_args(
    url: &str,
    save_dir: &str,
    temp_dir: &str,
    settings: &AppSettings,
    ffmpeg_path: Option<&Path>,
    js_runtime: Option<&str>,
    use_aria2: bool,
) -> Vec<String> {
    let mut args = vec![
        "--newline".to_string(),
        "--no-colors".to_string(),
        "--no-simulate".to_string(),
        "--progress".to_string(),
        "--no-quiet".to_string(),
        "--progress-delta".to_string(),
        "0.2".to_string(),
        "--no-mtime".to_string(),
        "--force-overwrites".to_string(),
        "--windows-filenames".to_string(),
        "--no-playlist".to_string(),
        "--http-chunk-size".to_string(),
        "10M".to_string(),
        "--buffer-size".to_string(),
        "16K".to_string(),
        "--no-resize-buffer".to_string(),
        "--retries".to_string(),
        "10".to_string(),
        "--fragment-retries".to_string(),
        "10".to_string(),
        "-N".to_string(),
        settings.concurrent_fragments.clamp(1, 16).to_string(),
        "--postprocessor-args".to_string(),
        "Merger:-y".to_string(),
        "--print".to_string(),
        "before_dl:META::%(title)s::%(thumbnail)s::%(duration_string)s::%(resolution)s".to_string(),
        "--print".to_string(),
        "after_move:FILE::%(filepath)s".to_string(),
        "--progress-template".to_string(),
        "download:PROG::%(progress._percent_str)s::%(progress._speed_str)s::%(progress._eta_str)s::%(progress._total_bytes_estimate_str)s".to_string(),
        "--progress-template".to_string(),
        "postprocess:POST::%(progress.status)s".to_string(),
        "-P".to_string(),
        format!("home:{save_dir}"),
        "-P".to_string(),
        format!("temp:{temp_dir}"),
        "-o".to_string(),
        "%(title)s.%(ext)s".to_string(),
    ];

    if use_aria2 {
        let conns = settings.concurrent_fragments.clamp(8, 16);
        args.push("--downloader".to_string());
        args.push("aria2c".to_string());
        args.push("--downloader-args".to_string());
        args.push(format!(
            "aria2c:-x {conns} -s {conns} -k 1M --file-allocation=none --summary-interval=1 --console-log-level=notice"
        ));
    }

    if let Some(ffmpeg) = ffmpeg_path {
        if let Some(dir) = ffmpeg.parent() {
            args.push("--ffmpeg-location".to_string());
            args.push(dir.to_string_lossy().to_string());
        }
    }

    if let Some(rt) = js_runtime {
        args.push("--js-runtimes".to_string());
        args.push(rt.to_string());
    }

    if settings.mode == "audio" {
        args.push("-x".to_string());
        args.push("--audio-format".to_string());
        args.push(settings.audio_format.clone());
        args.push("--audio-quality".to_string());
        args.push("0".to_string());
    } else {
        let format_selector = match settings.max_resolution.as_str() {
            "best" => {
                if settings.video_format == "mp4" {
                    "bv*[ext=mp4]+ba[ext=m4a]/bv*+ba/b".to_string()
                } else {
                    "bv*+ba/b".to_string()
                }
            }
            height => {
                if settings.video_format == "mp4" {
                    format!(
                        "bv*[height<={h}][ext=mp4]+ba[ext=m4a]/bv*[height<={h}]+ba/b[height<={h}]/bv*+ba/b",
                        h = height
                    )
                } else {
                    format!(
                        "bv*[height<={h}]+ba/b[height<={h}]/bv*+ba/b",
                        h = height
                    )
                }
            }
        };
        args.push("-f".to_string());
        args.push(format_selector);
        args.push("--merge-output-format".to_string());
        args.push(settings.video_format.clone());
    }

    if settings.embed_thumbnail {
        args.push("--embed-thumbnail".to_string());
    }
    if settings.download_subtitles {
        args.push("--write-auto-subs".to_string());
        args.push("--embed-subs".to_string());
    }

    args.push(url.to_string());
    args
}

fn clean_field(s: &str) -> String {
    let trimmed = s.trim();
    if trimmed == "NA"
        || trimmed == "N/A"
        || trimmed == "None"
        || trimmed == "Unknown"
        || trimmed == "Unknown B/s"
    {
        String::new()
    } else {
        trimmed.to_string()
    }
}

pub fn parse_output_line(line: &str, task: &mut DownloadTask) {
    let trimmed = line.trim();
    if let Some(rest) = trimmed.strip_prefix("META::") {
        let parts: Vec<&str> = rest.splitn(4, "::").collect();
        if let Some(title) = parts.first() {
            let t = clean_field(title);
            if !t.is_empty() {
                task.title = t;
            }
        }
        if let Some(thumb) = parts.get(1) {
            let th = clean_field(thumb);
            if !th.is_empty() {
                task.thumbnail_url = th;
            }
        }
        if let Some(dur) = parts.get(2) {
            let d = clean_field(dur);
            if !d.is_empty() {
                task.duration = d;
            }
        }
        if let Some(res) = parts.get(3) {
            let r = clean_field(res);
            if !r.is_empty() {
                task.resolution = r;
            }
        }
        if matches!(task.status, TaskStatus::Queued | TaskStatus::Fetching) {
            task.status = TaskStatus::Downloading;
        }
    } else if let Some(rest) = trimmed.strip_prefix("PROG::") {
        let parts: Vec<&str> = rest.splitn(4, "::").collect();
        if let Some(pct_str) = parts.first() {
            let clean_pct = pct_str.trim().trim_end_matches('%').trim();
            if let Ok(pct) = clean_pct.parse::<f64>() {
                task.progress = pct.clamp(0.0, 100.0);
            }
        }
        if let Some(speed) = parts.get(1) {
            let sp = clean_field(speed);
            if !sp.is_empty() {
                task.speed = sp;
            }
        }
        if let Some(eta) = parts.get(2) {
            let e = clean_field(eta);
            if !e.is_empty() {
                task.eta = e;
            }
        }
        if let Some(size) = parts.get(3) {
            let sz = clean_field(size);
            if !sz.is_empty() {
                task.total_size = sz;
            }
        }
        task.status = TaskStatus::Downloading;
    } else if let Some(rest) = trimmed.strip_prefix("POST::") {
        let status_str = rest.trim();
        if status_str == "started" || status_str == "processing" {
            task.status = TaskStatus::Merging;
            task.progress = 100.0;
            task.speed.clear();
            task.eta.clear();
        }
    } else if let Some(rest) = trimmed.strip_prefix("FILE::") {
        let path = clean_field(rest);
        if !path.is_empty() {
            task.output_file = path;
        }
    } else if trimmed.starts_with("[#") && trimmed.contains("%)") {
        // Parse aria2c progress line, e.g.:
        // [#1a2b3c 12.4MiB/45.2MiB(27%) CN:16 DL:18.5MiB ETA:2s]
        if let (Some(open), Some(close)) = (trimmed.find('('), trimmed.find("%)")) {
            if open + 1 < close {
                if let Ok(pct) = trimmed[open + 1..close].trim().parse::<f64>() {
                    task.progress = pct.clamp(0.0, 100.0);
                }
            }
        }
        if let Some(slash) = trimmed.find('/') {
            if let Some(open) = trimmed[slash + 1..].find('(') {
                let sz = clean_field(&trimmed[slash + 1..slash + 1 + open]);
                if !sz.is_empty() {
                    task.total_size = sz;
                }
            }
        }
        for token in trimmed.trim_end_matches(']').split_whitespace() {
            if let Some(dl) = token.strip_prefix("DL:") {
                let sp = clean_field(dl);
                if !sp.is_empty() {
                    task.speed = if sp.ends_with("/s") {
                        sp
                    } else {
                        format!("{sp}/s")
                    };
                }
            } else if let Some(eta) = token.strip_prefix("ETA:") {
                let e = clean_field(eta);
                if !e.is_empty() {
                    task.eta = e;
                }
            }
        }
        task.status = TaskStatus::Downloading;
    } else if trimmed.starts_with("[Merger]") || trimmed.starts_with("[ExtractAudio]") {
        task.status = TaskStatus::Merging;
        task.progress = 100.0;
        task.speed.clear();
        task.eta.clear();
    }
}

pub fn is_playlist_url(url: &str) -> bool {
    let lower = url.to_lowercase();
    if lower.contains("/playlist?") || lower.contains("/playlist/") {
        return true;
    }
    // If URL has list= without v=, treat it as a playlist
    if lower.contains("list=") && !lower.contains("v=") {
        return true;
    }
    false
}

pub fn expand_url(url: &str, exe_dir: &Path) -> Vec<String> {
    let trimmed = url.trim();
    if trimmed.is_empty() {
        return Vec::new();
    }
    if !is_playlist_url(trimmed) {
        return vec![trimmed.to_string()];
    }

    let Some(yt_dlp) = find_binary("yt-dlp.exe", exe_dir).or_else(|| find_binary("yt-dlp", exe_dir)) else {
        return vec![trimmed.to_string()];
    };

    let mut cmd = StdCommand::new(yt_dlp);
    let mut args = vec![
        "--flat-playlist".to_string(),
        "--no-warnings".to_string(),
        "--no-colors".to_string(),
    ];
    if let Some(rt) = find_js_runtime(exe_dir) {
        args.push("--js-runtimes".to_string());
        args.push(rt);
    }
    args.extend([
        "--print".to_string(),
        "%(webpage_url)s".to_string(),
        trimmed.to_string(),
    ]);
    cmd.args(&args)
        .env("PYTHONUTF8", "1")
        .env("PYTHONIOENCODING", "utf-8");
    #[cfg(windows)]
    cmd.creation_flags(CREATE_NO_WINDOW);

    match cmd.output() {
        Ok(out) if out.status.success() => {
            let stdout = decode_process_line(&out.stdout);
            let urls: Vec<String> = stdout
                .lines()
                .map(|l| l.trim().to_string())
                .filter(|l| l.starts_with("http://") || l.starts_with("https://"))
                .collect();
            if urls.is_empty() {
                vec![trimmed.to_string()]
            } else {
                urls
            }
        }
        _ => vec![trimmed.to_string()],
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_build_ytdlp_args_video_1080_mp4() {
        let settings = AppSettings::default();
        let args = build_ytdlp_args(
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            "C:\\Users\\Test\\Downloads",
            "C:\\Temp\\ytd",
            &settings,
            Some(Path::new("C:\\bin\\ffmpeg.exe")),
            Some("node:C:\\Program Files\\nodejs\\node.exe"),
            true,
        );
        assert!(args.contains(&"--js-runtimes".to_string()));
        assert!(args.contains(&"--progress".to_string()));
        assert!(args.contains(&"--no-quiet".to_string()));
        assert!(args.contains(&"--force-overwrites".to_string()));
        assert!(args.contains(&"--http-chunk-size".to_string()));
        assert!(args.contains(&"aria2c".to_string()));
        assert!(args.contains(&"temp:C:\\Temp\\ytd".to_string()));
        assert!(args.contains(&"-N".to_string()));
        assert!(args.contains(&"8".to_string()));
        assert!(args.contains(&"--merge-output-format".to_string()));
        assert!(args.contains(&"mp4".to_string()));
        assert!(args.contains(&"--ffmpeg-location".to_string()));
        assert!(args.contains(&"C:\\bin".to_string()));
        assert!(args.iter().any(|a| a.contains("height<=720")));
    }

    #[test]
    fn test_build_ytdlp_args_audio_mp3() {
        let mut settings = AppSettings::default();
        settings.mode = "audio".to_string();
        settings.audio_format = "mp3".to_string();
        settings.embed_thumbnail = true;
        let args = build_ytdlp_args(
            "https://youtu.be/dQw4w9WgXcQ",
            "D:\\Music",
            "C:\\Temp\\ytd",
            &settings,
            None,
            None,
            false,
        );
        assert!(args.contains(&"-x".to_string()));
        assert!(args.contains(&"--audio-format".to_string()));
        assert!(args.contains(&"mp3".to_string()));
        assert!(args.contains(&"--embed-thumbnail".to_string()));
        assert!(!args.contains(&"--merge-output-format".to_string()));
    }

    #[test]
    fn test_parse_output_lines() {
        let mut task = DownloadTask::new(
            "1".into(),
            "https://youtu.be/abc".into(),
            "C:\\Downloads".into(),
            100,
        );

        parse_output_line(
            "META::Awesome Video::https://i.ytimg.com/vi/abc/hqdefault.jpg::04:12::1920x1080",
            &mut task,
        );
        assert_eq!(task.title, "Awesome Video");
        assert_eq!(task.thumbnail_url, "https://i.ytimg.com/vi/abc/hqdefault.jpg");
        assert_eq!(task.duration, "04:12");
        assert_eq!(task.resolution, "1920x1080");
        assert_eq!(task.status, TaskStatus::Downloading);

        parse_output_line("PROG:: 45.6%::12.5MiB/s::00:07::120.4MiB", &mut task);
        assert!((task.progress - 45.6).abs() < 0.01);
        assert_eq!(task.speed, "12.5MiB/s");
        assert_eq!(task.eta, "00:07");
        assert_eq!(task.total_size, "120.4MiB");

        parse_output_line("POST::started", &mut task);
        assert_eq!(task.status, TaskStatus::Merging);
        assert_eq!(task.progress, 100.0);

        parse_output_line("FILE::C:\\Downloads\\Awesome Video.mp4", &mut task);
        assert_eq!(task.output_file, "C:\\Downloads\\Awesome Video.mp4");

        parse_output_line(
            "[#1a2b3c 12.4MiB/45.2MiB(27%) CN:16 DL:18.5MiB ETA:2s]",
            &mut task,
        );
        assert!((task.progress - 27.0).abs() < 0.01);
        assert_eq!(task.speed, "18.5MiB/s");
        assert_eq!(task.eta, "2s");
        assert_eq!(task.total_size, "45.2MiB");
    }

    #[test]
    fn test_settings_serialization_roundtrip() {
        let mut s = AppSettings::default();
        s.mode = "audio".into();
        s.audio_format = "flac".into();
        s.concurrent_fragments = 12;
        let json = serde_json::to_string(&s).unwrap();
        let parsed: AppSettings = serde_json::from_str(&json).unwrap();
        assert_eq!(parsed, s);
    }

    #[test]
    fn test_playlist_detection() {
        assert!(is_playlist_url("https://www.youtube.com/playlist?list=PL123"));
        assert!(!is_playlist_url("https://www.youtube.com/watch?v=abc&list=PL123"));
        assert!(!is_playlist_url("https://youtu.be/abc"));
    }
}
