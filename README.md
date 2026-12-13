# YTDownload

[![Platform](https://img.shields.io/badge/platform-Windows%20x64-0078D6?style=flat-square&logo=windows)](https://github.com/WhatskerBT/YTDownload)
[![Rust](https://img.shields.io/badge/core-Rust%20%28FFI%29-DEA584?style=flat-square&logo=rust)](https://www.rust-lang.org/)
[![Flutter](https://img.shields.io/badge/UI-Flutter%20Desktop-02569B?style=flat-square&logo=flutter)](https://flutter.dev/)
[![License: MIT](https://img.shields.io/badge/license-MIT-4ADE80?style=flat-square)](LICENSE)

A fast, lightweight, minimalist YouTube video & audio downloader for Windows built with a **Rust** async core (`cdylib` via `dart:ffi`) and a **Flutter Desktop** UI.

---

## Features

- **Configure once, download in one click** — Set your preferred quality (`720p` default, up to `4K` / `Best`), container (`MP4`, `MKV`, `WEBM`), or audio-only format (`MP3`, `M4A`, `OPUS`, `FLAC`) once and reuse it for every download.
- **Per-video save location picker** — Paste one or multiple URLs (via the input field, right-click context menu, `Ctrl+V`, or clicking the **Add** button to auto-read from the clipboard) and pick a destination folder for each video using the native Windows folder dialog (`IFileOpenDialog`).
- **High-speed download pipeline**:
  - Multi-threaded **Rust (`tokio`)** download manager with configurable concurrency limits.
  - Accelerated multi-connection downloads via **`aria2c`** (up to 16 parallel connections per stream), **`yt-dlp`**, and **`ffmpeg`**.
  - **Local SSD staging** — Downloads and `ffmpeg` stream remuxing run inside an app-local `.tmp` folder before moving the finished file sequentially to the target destination (eliminating read/write thrashing on USB flash drives and HDDs).
- **Self-contained & clean** — Settings (`settings.json`) and temporary staging files live strictly inside the application directory (with automatic cleanup on startup, task completion, and exit). No clutter left in `%APPDATA%` or `%TEMP%`.
- **Reliable process lifecycle** — Child processes are bound to a Windows Job Object (`JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`) so no orphan `yt-dlp` / `ffmpeg` / `aria2c` processes remain after closing the app.

---

## Architecture

```text
YTDownload/
├── rust_core/          # Rust cdylib (ytdownload_core.dll)
│   └── src/
│       ├── lib.rs      # C-ABI FFI exports & native folder dialog (rfd)
│       ├── manager.rs  # Async Tokio queue, concurrency semaphore, Windows Job Object
│       ├── engine.rs   # yt-dlp / aria2c / ffmpeg orchestration & CP1251/UTF-8 decoding
│       ├── config.rs   # Self-contained JSON settings & temp directory management
│       └── models.rs   # Serializable settings, task state, and engine status models
├── flutter_app/        # Flutter Windows Desktop client
│   └── lib/
│       ├── ffi/        # Typed dart:ffi bridge & top-level isolate helpers
│       ├── models/     # Dart models matching Rust JSON payloads
│       ├── theme/      # Minimalist dark theme with red accent palette
│       └── ui/         # Home screen, queue cards, and settings modal
├── installer/          # Inno Setup 6 script (YTDownload.iss)
├── setup_bins.ps1      # Downloads portable yt-dlp, ffmpeg, ffprobe, and aria2c
└── build.ps1           # End-to-end release build (Rust + Flutter + Windows Installer)
```

---

## Building from Source (Windows)

### Prerequisites

- **Rust** (`stable-x86_64-pc-windows-msvc`)
- **Flutter SDK** (Windows desktop enabled)
- **Visual Studio 2022 Build Tools** (Desktop development with C++, CMake, Windows 10/11 SDK)
- **Node.js** or **Deno** (optional, automatically detected as JS runtime for `yt-dlp`)
- **Inno Setup 6** (optional, required only to compile the `.exe` installer)

### Steps

```powershell
# 1. Clone the repository
git clone https://github.com/WhatskerBT/YTDownload.git
cd YTDownload

# 2. Download portable engine binaries (yt-dlp, ffmpeg, ffprobe, aria2c) into bin/
powershell -ExecutionPolicy Bypass -File .\setup_bins.ps1

# 3. Run tests and build the release app + Windows installer
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

Build outputs:
- Standalone executable: `flutter_app\build\windows\x64\runner\Release\YTDownload.exe`
- Windows installer: `dist\YTDownload-Setup-1.0.0.exe`

---

## Third-Party Tools

YTDownload bundles and orchestrates the following open-source tools at runtime (downloaded via `setup_bins.ps1`, not checked into git):
- [yt-dlp](https://github.com/yt-dlp/yt-dlp)
- [FFmpeg](https://ffmpeg.org/)
- [aria2](https://aria2.github.io/)

---

## License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.
