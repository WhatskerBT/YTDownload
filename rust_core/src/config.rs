use crate::models::AppSettings;
use std::fs;
use std::path::{Path, PathBuf};

fn is_dir_writable(dir: &Path) -> bool {
    let probe = dir.join(".ytd_write_probe");
    if fs::write(&probe, b"").is_ok() {
        let _ = fs::remove_file(&probe);
        true
    } else {
        false
    }
}

/// Keeps all app data inside `<exe_dir>` when writable (portable / per-user install),
/// falling back to `%LOCALAPPDATA%\YTDownload` only if installed in a read-only system dir.
pub fn app_data_root(exe_dir: &Path) -> PathBuf {
    if exe_dir.is_dir() && is_dir_writable(exe_dir) {
        exe_dir.to_path_buf()
    } else {
        dirs::data_local_dir()
            .unwrap_or_else(|| exe_dir.to_path_buf())
            .join("YTDownload")
    }
}

pub fn settings_file_path(exe_dir: &Path) -> PathBuf {
    app_data_root(exe_dir).join("settings.json")
}

pub fn temp_root_dir(exe_dir: &Path) -> PathBuf {
    app_data_root(exe_dir).join(".tmp")
}

pub fn load_settings(exe_dir: &Path) -> AppSettings {
    let path = settings_file_path(exe_dir);
    match fs::read_to_string(&path) {
        Ok(content) => serde_json::from_str::<AppSettings>(&content)
            .map(|s| s.normalized())
            .unwrap_or_default(),
        Err(_) => AppSettings::default(),
    }
}

pub fn save_settings(exe_dir: &Path, settings: &AppSettings) -> Result<(), String> {
    let path = settings_file_path(exe_dir);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| format!("Failed to create config dir: {e}"))?;
    }
    let normalized = settings.clone().normalized();
    let json = serde_json::to_string_pretty(&normalized)
        .map_err(|e| format!("Failed to serialize settings: {e}"))?;
    fs::write(&path, json).map_err(|e| format!("Failed to write settings: {e}"))?;
    Ok(())
}
