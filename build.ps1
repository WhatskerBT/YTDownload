$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$RustDir = Join-Path $Root "rust_core"
$FlutterDir = Join-Path $Root "flutter_app"
$BinDir = Join-Path $Root "bin"
$CargoExe = Join-Path $env:USERPROFILE ".cargo\bin\cargo.exe"
$FlutterBat = "C:\dev\flutter\bin\flutter.bat"

if (-not (Test-Path $CargoExe)) {
    $CargoExe = "cargo"
}
if (-not (Test-Path $FlutterBat)) {
    $FlutterBat = "flutter"
}

Write-Host "==> [1/3] Building Rust core (release)..." -ForegroundColor Cyan
Push-Location $RustDir
& $CargoExe test
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
& $CargoExe build --release
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
Pop-Location

Write-Host "==> [2/3] Building Flutter Windows app (release)..." -ForegroundColor Cyan
$env:PUB_CACHE = "C:\dev\.pub-cache"
New-Item -ItemType Directory -Path $env:PUB_CACHE -Force | Out-Null

# Pick an unused drive letter so MSBuild / gen_snapshot never sees non-ASCII path segments
$DriveLetter = @("Y", "X", "W", "V", "Z") | Where-Object { -not (Test-Path "${_}:\") } | Select-Object -First 1
if (-not $DriveLetter) {
    throw "No free drive letter available for temporary subst mapping."
}

$DriveRoot = "${DriveLetter}:"
subst $DriveRoot $Root
if ($LASTEXITCODE -ne 0) {
    throw "Failed to map temporary drive $DriveRoot -> $Root"
}

try {
    $SubstFlutterDir = "$DriveRoot\flutter_app"
    $CacheFile = Join-Path $SubstFlutterDir "build\windows\x64\CMakeCache.txt"
    if (Test-Path $CacheFile) {
        $cacheContent = Get-Content $CacheFile -Raw
        if ($cacheContent -match "[^\x00-\x7F]") {
            Remove-Item -Recurse -Force (Join-Path $SubstFlutterDir "build") -ErrorAction SilentlyContinue
            Remove-Item -Recurse -Force (Join-Path $SubstFlutterDir ".dart_tool") -ErrorAction SilentlyContinue
        }
    }

    Push-Location $SubstFlutterDir
    try {
        & $FlutterBat pub get
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        & $FlutterBat build windows --release
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        Pop-Location
    }
} finally {
    subst $DriveRoot /D | Out-Null
}

Write-Host "==> [3/3] Bundling DLL & engine binaries..." -ForegroundColor Cyan
$ReleaseDir = Join-Path $FlutterDir "build\windows\x64\runner\Release"
$ReleaseBinDir = Join-Path $ReleaseDir "bin"
New-Item -ItemType Directory -Path $ReleaseBinDir -Force | Out-Null

Copy-Item (Join-Path $RustDir "target\release\ytdownload_core.dll") -Destination $ReleaseDir -Force
foreach ($exe in @("yt-dlp.exe", "ffmpeg.exe", "ffprobe.exe", "aria2c.exe")) {
    $src = Join-Path $BinDir $exe
    $dst = Join-Path $ReleaseBinDir $exe
    if (Test-Path $src) {
        $needCopy = -not (Test-Path $dst)
        if (-not $needCopy) {
            $needCopy = ((Get-Item $src).Length -ne (Get-Item $dst).Length)
        }
        if ($needCopy) {
            Copy-Item $src -Destination $ReleaseBinDir -Force
        }
    }
}

Write-Host ""
Write-Host "Build completed!" -ForegroundColor Green
Write-Host "Executable: $(Join-Path $ReleaseDir 'YTDownload.exe')" -ForegroundColor Green

$IssFile = Join-Path $Root "installer\YTDownload.iss"
$IsccExe = @(
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe",
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe")
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if ((Test-Path $IssFile) -and $IsccExe) {
    Write-Host "==> [4/4] Compiling Windows installer..." -ForegroundColor Cyan
    & $IsccExe $IssFile
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "Installer: $(Join-Path $Root 'dist\YTDownload-Setup-1.0.0.exe')" -ForegroundColor Green
}
