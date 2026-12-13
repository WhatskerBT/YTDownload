use serde::{Deserialize, Serialize};

fn default_true() -> bool {
    true
}

fn default_mode() -> String {
    "video".to_string()
}

fn default_max_resolution() -> String {
    "720".to_string()
}

fn default_video_format() -> String {
    "mp4".to_string()
}

fn default_audio_format() -> String {
    "mp3".to_string()
}

fn default_concurrent_downloads() -> u32 {
    3
}

fn default_concurrent_fragments() -> u32 {
    8
}

pub fn default_downloads_dir_string() -> String {
    dirs::download_dir()
        .or_else(|| dirs::home_dir().map(|h| h.join("Downloads")))
        .unwrap_or_else(|| std::path::PathBuf::from("."))
        .to_string_lossy()
        .to_string()
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(default)]
pub struct AppSettings {
    #[serde(default = "default_mode")]
    pub mode: String, // "video" | "audio"
    #[serde(default = "default_max_resolution")]
    pub max_resolution: String, // "best" | "2160" | "1440" | "1080" | "720" | "480"
    #[serde(default = "default_video_format")]
    pub video_format: String, // "mp4" | "mkv" | "webm"
    #[serde(default = "default_audio_format")]
    pub audio_format: String, // "mp3" | "m4a" | "opus" | "flac"
    #[serde(default = "default_true")]
    pub ask_folder_per_video: bool,
    pub default_save_dir: String,
    pub last_save_dir: String,
    #[serde(default = "default_concurrent_downloads")]
    pub max_concurrent_downloads: u32,
    #[serde(default = "default_concurrent_fragments")]
    pub concurrent_fragments: u32,
    pub embed_thumbnail: bool,
    pub download_subtitles: bool,
}

impl Default for AppSettings {
    fn default() -> Self {
        let dl = default_downloads_dir_string();
        Self {
            mode: default_mode(),
            max_resolution: default_max_resolution(),
            video_format: default_video_format(),
            audio_format: default_audio_format(),
            ask_folder_per_video: true,
            default_save_dir: dl.clone(),
            last_save_dir: dl,
            max_concurrent_downloads: default_concurrent_downloads(),
            concurrent_fragments: default_concurrent_fragments(),
            embed_thumbnail: false,
            download_subtitles: false,
        }
    }
}

impl AppSettings {
    pub fn normalized(mut self) -> Self {
        if self.mode != "video" && self.mode != "audio" {
            self.mode = default_mode();
        }
        if !matches!(
            self.max_resolution.as_str(),
            "best" | "2160" | "1440" | "1080" | "720" | "480"
        ) {
            self.max_resolution = default_max_resolution();
        }
        if !matches!(self.video_format.as_str(), "mp4" | "mkv" | "webm") {
            self.video_format = default_video_format();
        }
        if !matches!(self.audio_format.as_str(), "mp3" | "m4a" | "opus" | "flac") {
            self.audio_format = default_audio_format();
        }
        self.max_concurrent_downloads = self.max_concurrent_downloads.clamp(1, 6);
        self.concurrent_fragments = self.concurrent_fragments.clamp(1, 16);
        if self.default_save_dir.trim().is_empty() {
            self.default_save_dir = default_downloads_dir_string();
        }
        if self.last_save_dir.trim().is_empty() {
            self.last_save_dir = self.default_save_dir.clone();
        }
        self
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum TaskStatus {
    Queued,
    Fetching,
    Downloading,
    Merging,
    Completed,
    Cancelled,
    Failed,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DownloadTask {
    pub id: String,
    pub url: String,
    pub save_dir: String,
    pub title: String,
    pub thumbnail_url: String,
    pub duration: String,
    pub resolution: String,
    pub status: TaskStatus,
    pub progress: f64,
    pub speed: String,
    pub eta: String,
    pub total_size: String,
    pub output_file: String,
    pub error: Option<String>,
    pub created_at: u64,
}

impl DownloadTask {
    pub fn new(id: String, url: String, save_dir: String, created_at: u64) -> Self {
        Self {
            id,
            url,
            save_dir,
            title: String::new(),
            thumbnail_url: String::new(),
            duration: String::new(),
            resolution: String::new(),
            status: TaskStatus::Queued,
            progress: 0.0,
            speed: String::new(),
            eta: String::new(),
            total_size: String::new(),
            output_file: String::new(),
            error: None,
            created_at,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EngineStatus {
    pub yt_dlp_path: Option<String>,
    pub yt_dlp_version: Option<String>,
    pub ffmpeg_path: Option<String>,
    pub ready: bool,
}
