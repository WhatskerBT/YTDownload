import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';
import '../theme/app_theme.dart';

class QueueItemCard extends StatefulWidget {
  final DownloadTask task;
  final VoidCallback onOpenFolder;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  const QueueItemCard({
    super.key,
    required this.task,
    required this.onOpenFolder,
    required this.onCancel,
    required this.onRetry,
    required this.onRemove,
  });

  @override
  State<QueueItemCard> createState() => _QueueItemCardState();
}

class _QueueItemCardState extends State<QueueItemCard> {
  bool _hovered = false;

  String get _displayTitle {
    if (widget.task.title.isNotEmpty) return widget.task.title;
    return widget.task.url;
  }

  String get _folderLabel {
    final dir = widget.task.saveDir;
    if (dir.isEmpty) return '';
    final base = p.basename(dir);
    return base.isNotEmpty ? base : dir;
  }

  Color get _progressColor {
    switch (widget.task.status) {
      case TaskStatus.completed:
        return AppColors.success;
      case TaskStatus.failed:
        return AppColors.error;
      case TaskStatus.merging:
        return AppColors.warning;
      case TaskStatus.cancelled:
        return AppColors.textMuted;
      default:
        return AppColors.progressActive;
    }
  }

  String get _statusLine {
    final t = widget.task;
    switch (t.status) {
      case TaskStatus.queued:
        return 'У черзі...';
      case TaskStatus.fetching:
        return 'Отримання інформації...';
      case TaskStatus.downloading:
        final parts = <String>['${t.progress.toStringAsFixed(1)}%'];
        if (t.speed.isNotEmpty) parts.add(t.speed);
        if (t.eta.isNotEmpty) parts.add('ETA ${t.eta}');
        if (t.totalSize.isNotEmpty) parts.add(t.totalSize);
        if (t.resolution.isNotEmpty) parts.add(t.resolution);
        return parts.join('  •  ');
      case TaskStatus.merging:
        return 'Об’єднання потоків (ffmpeg)...';
      case TaskStatus.completed:
        final parts = <String>['Готово'];
        if (t.totalSize.isNotEmpty) parts.add(t.totalSize);
        if (t.duration.isNotEmpty) parts.add(t.duration);
        if (t.resolution.isNotEmpty) parts.add(t.resolution);
        return parts.join('  •  ');
      case TaskStatus.cancelled:
        return 'Скасовано';
      case TaskStatus.failed:
        return t.error?.isNotEmpty == true ? t.error! : 'Помилка завантаження';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _hovered ? AppColors.cardHoverBg : AppColors.cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: t.status == TaskStatus.failed
                ? AppColors.error.withValues(alpha: 0.4)
                : AppColors.borderSubtle,
          ),
        ),
        child: Row(
          children: [
            _Thumbnail(url: t.thumbnailUrl, duration: t.duration),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (_folderLabel.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: t.saveDir,
                          child: InkWell(
                            onTap: widget.onOpenFolder,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.inputBg,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.borderSubtle),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.folder_outlined,
                                    size: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 130),
                                    child: Text(
                                      _folderLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: t.status == TaskStatus.fetching
                          ? null
                          : (t.progress.clamp(0.0, 100.0) / 100.0),
                      minHeight: 3,
                      backgroundColor: AppColors.progressTrack,
                      valueColor: AlwaysStoppedAnimation<Color>(_progressColor),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _statusLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.status == TaskStatus.failed
                          ? AppColors.error
                          : t.status == TaskStatus.completed
                              ? AppColors.success
                              : AppColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (t.status == TaskStatus.completed)
                  _ActionIcon(
                    icon: Icons.folder_open_outlined,
                    tooltip: 'Відкрити папку',
                    onTap: widget.onOpenFolder,
                  ),
                if (t.status == TaskStatus.failed || t.status == TaskStatus.cancelled)
                  _ActionIcon(
                    icon: Icons.refresh_rounded,
                    tooltip: 'Повторити',
                    onTap: widget.onRetry,
                  ),
                if (t.status.isActive)
                  _ActionIcon(
                    icon: Icons.close_rounded,
                    tooltip: 'Скасувати',
                    onTap: widget.onCancel,
                  )
                else
                  _ActionIcon(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Прибрати зі списку',
                    onTap: widget.onRemove,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final String url;
  final String duration;

  const _Thumbnail({required this.url, required this.duration});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 96,
            height: 54,
            color: AppColors.topBarBg,
            child: url.isNotEmpty
                ? Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.textMuted,
                      size: 26,
                    ),
                  )
                : const Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.textMuted,
                    size: 26,
                  ),
          ),
        ),
        if (duration.isNotEmpty)
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                duration,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: AppColors.textSecondary),
        splashRadius: 18,
        padding: const EdgeInsets.all(6),
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        hoverColor: AppColors.surfaceElevated,
      ),
    );
  }
}
