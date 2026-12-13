$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$BinDir = Join-Path $Root "bin"
New-Item -ItemType Directory -Path $BinDir -Force | Out-Null

if (-not (Test-Path "$BinDir\yt-dlp.exe")) {
    Write-Host "==> Downloading yt-dlp.exe..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" -OutFile "$BinDir\yt-dlp.exe"
}

if (-not (Test-Path "$BinDir\ffmpeg.exe")) {
    Write-Host "==> Downloading ffmpeg & ffprobe..." -ForegroundColor Cyan
    $zip = Join-Path $env:TEMP "ffmpeg-essentials.zip"
    $ext = Join-Path $env:TEMP "ffmpeg-extract"
    Invoke-WebRequest -Uri "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip" -OutFile $zip
    Remove-Item $ext -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive -Path $zip -DestinationPath $ext -Force
    Get-ChildItem -Path $ext -Recurse -Include "ffmpeg.exe", "ffprobe.exe" | Copy-Item -Destination $BinDir -Force
    Remove-Item $zip, $ext -Recurse -Force -ErrorAction SilentlyContinue
}

if (-not (Test-Path "$BinDir\aria2c.exe")) {
    Write-Host "==> Downloading aria2c.exe..." -ForegroundColor Cyan
    $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/aria2/aria2/releases/latest" -Headers @{ "User-Agent" = "YTDownload" }
    $asset = $rel.assets | Where-Object { $_.name -match "win-64bit.*\.zip$" } | Select-Object -First 1
    $zip = Join-Path $env:TEMP "aria2.zip"
    $ext = Join-Path $env:TEMP "aria2-extract"
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip
    Remove-Item $ext -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive -Path $zip -DestinationPath $ext -Force
    Get-ChildItem -Path $ext -Recurse -Filter "aria2c.exe" | Copy-Item -Destination $BinDir -Force
    Remove-Item $zip, $ext -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "All engine binaries are ready in $BinDir" -ForegroundColor Green
