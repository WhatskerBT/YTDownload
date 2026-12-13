mod config;
mod engine;
mod manager;
mod models;

use manager::DownloadManager;
use models::AppSettings;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::path::PathBuf;
use std::sync::OnceLock;

static MANAGER: OnceLock<DownloadManager> = OnceLock::new();

fn c_str_to_string(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    unsafe { CStr::from_ptr(ptr).to_str().ok().map(|s| s.to_string()) }
}

fn string_to_c_ptr(s: String) -> *mut c_char {
    // Strip interior NUL bytes just in case
    let clean = s.replace('\0', "");
    CString::new(clean)
        .map(|c| c.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

#[no_mangle]
pub extern "C" fn ytd_init(exe_dir: *const c_char) -> i32 {
    if MANAGER.get().is_some() {
        return 0;
    }
    let dir = c_str_to_string(exe_dir)
        .filter(|s| !s.trim().is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| std::env::current_dir().unwrap_or_else(|_| PathBuf::from(".")));

    match DownloadManager::new(dir) {
        Ok(mgr) => {
            let _ = MANAGER.set(mgr);
            0
        }
        Err(_) => -1,
    }
}

#[no_mangle]
pub extern "C" fn ytd_get_settings() -> *mut c_char {
    let Some(mgr) = MANAGER.get() else {
        return string_to_c_ptr(serde_json::to_string(&AppSettings::default()).unwrap_or_default());
    };
    let json = serde_json::to_string(&mgr.get_settings()).unwrap_or_else(|_| "{}".to_string());
    string_to_c_ptr(json)
}

#[no_mangle]
pub extern "C" fn ytd_save_settings(json: *const c_char) -> i32 {
    let Some(mgr) = MANAGER.get() else {
        return -1;
    };
    let Some(raw) = c_str_to_string(json) else {
        return -2;
    };
    let Ok(parsed) = serde_json::from_str::<AppSettings>(&raw) else {
        return -3;
    };
    match mgr.save_settings(parsed) {
        Ok(_) => 0,
        Err(_) => -4,
    }
}

#[no_mangle]
pub extern "C" fn ytd_enqueue(url: *const c_char, save_dir: *const c_char) -> *mut c_char {
    let Some(mgr) = MANAGER.get() else {
        return string_to_c_ptr(String::new());
    };
    let Some(url_str) = c_str_to_string(url) else {
        return string_to_c_ptr(String::new());
    };
    let dir_str = c_str_to_string(save_dir).unwrap_or_default();
    let id = mgr.enqueue(url_str, dir_str);
    string_to_c_ptr(id)
}

#[no_mangle]
pub extern "C" fn ytd_expand_url(url: *const c_char) -> *mut c_char {
    let Some(mgr) = MANAGER.get() else {
        return string_to_c_ptr("[]".to_string());
    };
    let Some(url_str) = c_str_to_string(url) else {
        return string_to_c_ptr("[]".to_string());
    };
    let list = mgr.expand_url(&url_str);
    let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string());
    string_to_c_ptr(json)
}

#[no_mangle]
pub extern "C" fn ytd_get_queue_snapshot() -> *mut c_char {
    let Some(mgr) = MANAGER.get() else {
        return string_to_c_ptr("[]".to_string());
    };
    string_to_c_ptr(mgr.snapshot_json())
}

#[no_mangle]
pub extern "C" fn ytd_cancel_task(id: *const c_char) -> i32 {
    let Some(mgr) = MANAGER.get() else {
        return -1;
    };
    let Some(id_str) = c_str_to_string(id) else {
        return -2;
    };
    if mgr.cancel_task(&id_str) {
        0
    } else {
        1
    }
}

#[no_mangle]
pub extern "C" fn ytd_retry_task(id: *const c_char) -> i32 {
    let Some(mgr) = MANAGER.get() else {
        return -1;
    };
    let Some(id_str) = c_str_to_string(id) else {
        return -2;
    };
    if mgr.retry_task(&id_str) {
        0
    } else {
        1
    }
}

#[no_mangle]
pub extern "C" fn ytd_remove_task(id: *const c_char) -> i32 {
    let Some(mgr) = MANAGER.get() else {
        return -1;
    };
    let Some(id_str) = c_str_to_string(id) else {
        return -2;
    };
    if mgr.remove_task(&id_str) {
        0
    } else {
        1
    }
}

#[no_mangle]
pub extern "C" fn ytd_clear_completed() -> i32 {
    let Some(mgr) = MANAGER.get() else {
        return -1;
    };
    mgr.clear_completed() as i32
}

#[no_mangle]
pub extern "C" fn ytd_get_engine_status() -> *mut c_char {
    let Some(mgr) = MANAGER.get() else {
        return string_to_c_ptr("{}".to_string());
    };
    let json = serde_json::to_string(&mgr.get_engine_status()).unwrap_or_else(|_| "{}".to_string());
    string_to_c_ptr(json)
}

#[no_mangle]
pub extern "C" fn ytd_pick_folder(title: *const c_char, initial_dir: *const c_char) -> *mut c_char {
    let title_str = c_str_to_string(title).unwrap_or_default();
    let dir_str = c_str_to_string(initial_dir).unwrap_or_default();

    // Run on a pristine OS thread so COM STA initialization always succeeds cleanly.
    let picked = std::thread::spawn(move || {
        let mut dialog = rfd::FileDialog::new();
        if !title_str.trim().is_empty() {
            dialog = dialog.set_title(&title_str);
        }
        if !dir_str.trim().is_empty() {
            let p = PathBuf::from(dir_str.trim());
            if p.is_dir() {
                dialog = dialog.set_directory(p);
            }
        }
        dialog
            .pick_folder()
            .map(|p| p.to_string_lossy().to_string())
            .unwrap_or_default()
    })
    .join()
    .unwrap_or_default();

    string_to_c_ptr(picked)
}

#[no_mangle]
pub extern "C" fn ytd_shutdown() -> i32 {
    if let Some(mgr) = MANAGER.get() {
        mgr.shutdown_all();
    }
    0
}

#[no_mangle]
pub extern "C" fn ytd_free_string(ptr: *mut c_char) {
    if ptr.is_null() {
        return;
    }
    unsafe {
        drop(CString::from_raw(ptr));
    }
}
