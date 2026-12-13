class AppSettings {
  final String mode; // 'video' | 'audio'
  final String maxResolution; // 'best' | '2160' | '1440' | '1080' | '720' | '480'
  final String videoFormat; // 'mp4' | 'mkv' | 'webm'
  final String audioFormat; // 'mp3' | 'm4a' | 'opus' | 'flac'
  final bool askFolderPerVideo;
  final String defaultSaveDir;
  final String lastSaveDir;
  final int maxConcurrentDownloads;
  final int concurrentFragments;
  final bool embedThumbnail;
  final bool downloadSubtitles;

  const AppSettings({
    this.mode = 'video',
    this.maxResolution = '720',
    this.videoFormat = 'mp4',
    this.audioFormat = 'mp3',
    this.askFolderPerVideo = true,
    this.defaultSaveDir = '',
    this.lastSaveDir = '',
    this.maxConcurrentDownloads = 3,
    this.concurrentFragments = 8,
    this.embedThumbnail = false,
    this.downloadSubtitles = false,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      mode: (json['mode'] as String?) ?? 'video',
      maxResolution: (json['max_resolution'] as String?) ?? '720',
      videoFormat: (json['video_format'] as String?) ?? 'mp4',
      audioFormat: (json['audio_format'] as String?) ?? 'mp3',
      askFolderPerVideo: (json['ask_folder_per_video'] as bool?) ?? true,
      defaultSaveDir: (json['default_save_dir'] as String?) ?? '',
      lastSaveDir: (json['last_save_dir'] as String?) ?? '',
      maxConcurrentDownloads: (json['max_concurrent_downloads'] as num?)?.toInt() ?? 3,
      concurrentFragments: (json['concurrent_fragments'] as num?)?.toInt() ?? 8,
      embedThumbnail: (json['embed_thumbnail'] as bool?) ?? false,
      downloadSubtitles: (json['download_subtitles'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode,
        'max_resolution': maxResolution,
        'video_format': videoFormat,
        'audio_format': audioFormat,
        'ask_folder_per_video': askFolderPerVideo,
        'default_save_dir': defaultSaveDir,
        'last_save_dir': lastSaveDir,
        'max_concurrent_downloads': maxConcurrentDownloads,
        'concurrent_fragments': concurrentFragments,
        'embed_thumbnail': embedThumbnail,
        'download_subtitles': downloadSubtitles,
      };

  AppSettings copyWith({
    String? mode,
    String? maxResolution,
    String? videoFormat,
    String? audioFormat,
    bool? askFolderPerVideo,
    String? defaultSaveDir,
    String? lastSaveDir,
    int? maxConcurrentDownloads,
    int? concurrentFragments,
    bool? embedThumbnail,
    bool? downloadSubtitles,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      maxResolution: maxResolution ?? this.maxResolution,
      videoFormat: videoFormat ?? this.videoFormat,
      audioFormat: audioFormat ?? this.audioFormat,
      askFolderPerVideo: askFolderPerVideo ?? this.askFolderPerVideo,
      defaultSaveDir: defaultSaveDir ?? this.defaultSaveDir,
      lastSaveDir: lastSaveDir ?? this.lastSaveDir,
      maxConcurrentDownloads: maxConcurrentDownloads ?? this.maxConcurrentDownloads,
      concurrentFragments: concurrentFragments ?? this.concurrentFragments,
      embedThumbnail: embedThumbnail ?? this.embedThumbnail,
      downloadSubtitles: downloadSubtitles ?? this.downloadSubtitles,
    );
  }
}

enum TaskStatus {
  queued,
  fetching,
  downloading,
  merging,
  completed,
  cancelled,
  failed;

  static TaskStatus fromString(String? value) {
    switch (value) {
      case 'queued':
        return TaskStatus.queued;
      case 'fetching':
        return TaskStatus.fetching;
      case 'downloading':
        return TaskStatus.downloading;
      case 'merging':
        return TaskStatus.merging;
      case 'completed':
        return TaskStatus.completed;
      case 'cancelled':
        return TaskStatus.cancelled;
      case 'failed':
        return TaskStatus.failed;
      default:
        return TaskStatus.queued;
    }
  }

  bool get isActive =>
      this == TaskStatus.queued ||
      this == TaskStatus.fetching ||
      this == TaskStatus.downloading ||
      this == TaskStatus.merging;

  bool get isFinished =>
      this == TaskStatus.completed ||
      this == TaskStatus.cancelled ||
      this == TaskStatus.failed;
}

class DownloadTask {
  final String id;
  final String url;
  final String saveDir;
  final String title;
  final String thumbnailUrl;
  final String duration;
  final String resolution;
  final TaskStatus status;
  final double progress;
  final String speed;
  final String eta;
  final String totalSize;
  final String outputFile;
  final String? error;
  final int createdAt;

  const DownloadTask({
    required this.id,
    required this.url,
    required this.saveDir,
    required this.title,
    required this.thumbnailUrl,
    required this.duration,
    required this.resolution,
    required this.status,
    required this.progress,
    required this.speed,
    required this.eta,
    required this.totalSize,
    required this.outputFile,
    required this.error,
    required this.createdAt,
  });

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    return DownloadTask(
      id: (json['id'] as String?) ?? '',
      url: (json['url'] as String?) ?? '',
      saveDir: (json['save_dir'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      thumbnailUrl: (json['thumbnail_url'] as String?) ?? '',
      duration: (json['duration'] as String?) ?? '',
      resolution: (json['resolution'] as String?) ?? '',
      status: TaskStatus.fromString(json['status'] as String?),
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      speed: (json['speed'] as String?) ?? '',
      eta: (json['eta'] as String?) ?? '',
      totalSize: (json['total_size'] as String?) ?? '',
      outputFile: (json['output_file'] as String?) ?? '',
      error: json['error'] as String?,
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class EngineStatus {
  final String? ytDlpPath;
  final String? ytDlpVersion;
  final String? ffmpegPath;
  final bool ready;

  const EngineStatus({
    this.ytDlpPath,
    this.ytDlpVersion,
    this.ffmpegPath,
    this.ready = false,
  });

  factory EngineStatus.fromJson(Map<String, dynamic> json) {
    return EngineStatus(
      ytDlpPath: json['yt_dlp_path'] as String?,
      ytDlpVersion: json['yt_dlp_version'] as String?,
      ffmpegPath: json['ffmpeg_path'] as String?,
      ready: (json['ready'] as bool?) ?? false,
    );
  }
}
