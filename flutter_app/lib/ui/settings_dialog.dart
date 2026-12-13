import 'package:material_ui/material_ui.dart';

import '../ffi/rust_bridge.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class SettingsDialog extends StatefulWidget {
  final AppSettings initialSettings;
  final EngineStatus engineStatus;
  final ValueChanged<AppSettings> onChanged;

  const SettingsDialog({
    super.key,
    required this.initialSettings,
    required this.engineStatus,
    required this.onChanged,
  });

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late AppSettings _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
  }

  void _update(AppSettings next) {
    setState(() => _settings = next);
    widget.onChanged(next);
  }

  Future<void> _pickDefaultDir() async {
    final initialDir = _settings.defaultSaveDir;
    final picked = await pickFolderAsync(
      title: 'Оберіть папку за замовчуванням',
      initialDir: initialDir,
    );
    if (picked != null && picked.isNotEmpty) {
      _update(_settings.copyWith(defaultSaveDir: picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = _settings.mode == 'video';

    return Dialog(
      backgroundColor: AppColors.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Налаштування',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      splashRadius: 18,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Mode selector
                const _SectionLabel('Тип завантаження'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _ChoiceChipButton(
                        label: 'Відео + Аудіо',
                        selected: isVideo,
                        onTap: () => _update(_settings.copyWith(mode: 'video')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ChoiceChipButton(
                        label: 'Тільки аудіо',
                        selected: !isVideo,
                        onTap: () => _update(_settings.copyWith(mode: 'audio')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Quality / Format
                if (isVideo) ...[
                  const _SectionLabel('Максимальна якість'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final q in const [
                        ('best', 'Найкраща'),
                        ('2160', '4K'),
                        ('1440', '2K'),
                        ('1080', '1080p'),
                        ('720', '720p'),
                        ('480', '480p'),
                      ])
                        _ChoiceChipButton(
                          label: q.$2,
                          selected: _settings.maxResolution == q.$1,
                          onTap: () => _update(_settings.copyWith(maxResolution: q.$1)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _SectionLabel('Формат відео'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final fmt in const ['mp4', 'mkv', 'webm'])
                        _ChoiceChipButton(
                          label: fmt.toUpperCase(),
                          selected: _settings.videoFormat == fmt,
                          onTap: () => _update(_settings.copyWith(videoFormat: fmt)),
                        ),
                    ],
                  ),
                ] else ...[
                  const _SectionLabel('Формат аудіо'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final fmt in const ['mp3', 'm4a', 'opus', 'flac'])
                        _ChoiceChipButton(
                          label: fmt.toUpperCase(),
                          selected: _settings.audioFormat == fmt,
                          onTap: () => _update(_settings.copyWith(audioFormat: fmt)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),

                // Ask folder per video
                _ToggleRow(
                  title: 'Питати папку для кожного відео',
                  subtitle: 'Відкривати вибір папки при додаванні кожного посилання',
                  value: _settings.askFolderPerVideo,
                  onChanged: (v) => _update(_settings.copyWith(askFolderPerVideo: v)),
                ),
                const SizedBox(height: 10),

                // Default save dir
                const _SectionLabel('Папка за замовчуванням'),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _pickDefaultDir,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.inputBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.folder_outlined,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _settings.defaultSaveDir.isEmpty
                                ? 'Не обрано'
                                : _settings.defaultSaveDir,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Змінити',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Speed / concurrency
                Row(
                  children: [
                    Expanded(
                      child: _SliderSetting(
                        label: 'Одночасні відео',
                        value: _settings.maxConcurrentDownloads,
                        min: 1,
                        max: 6,
                        onChanged: (v) => _update(
                          _settings.copyWith(maxConcurrentDownloads: v),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _SliderSetting(
                        label: 'Потоки на відео',
                        value: _settings.concurrentFragments,
                        min: 1,
                        max: 16,
                        onChanged: (v) => _update(
                          _settings.copyWith(concurrentFragments: v),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                _ToggleRow(
                  title: 'Вбудувати обкладинку',
                  subtitle: 'Додавати прев’ю у метадані файлу',
                  value: _settings.embedThumbnail,
                  onChanged: (v) => _update(_settings.copyWith(embedThumbnail: v)),
                ),
                const SizedBox(height: 6),
                _ToggleRow(
                  title: 'Субтитри',
                  subtitle: 'Завантажувати та вбудовувати автосубтитри',
                  value: _settings.downloadSubtitles,
                  onChanged: (v) => _update(_settings.copyWith(downloadSubtitles: v)),
                ),

                const SizedBox(height: 16),
                const Divider(color: AppColors.borderSubtle, height: 1),
                const SizedBox(height: 12),

                // Engine status footer
                Row(
                  children: [
                    _StatusDot(
                      ok: widget.engineStatus.ytDlpPath != null,
                      label: widget.engineStatus.ytDlpVersion != null
                          ? 'yt-dlp ${widget.engineStatus.ytDlpVersion}'
                          : 'yt-dlp не знайдено',
                    ),
                    const SizedBox(width: 14),
                    _StatusDot(
                      ok: widget.engineStatus.ffmpegPath != null,
                      label: widget.engineStatus.ffmpegPath != null
                          ? 'ffmpeg готовий'
                          : 'ffmpeg не знайдено',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _ChoiceChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.inputBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.borderSubtle,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? AppColors.topBarBg : AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: AppColors.topBarBg,
          activeTrackColor: AppColors.textPrimary,
          inactiveThumbColor: AppColors.textSecondary,
          inactiveTrackColor: AppColors.inputBg,
        ),
      ],
    );
  }
}

class _SliderSetting extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const _SliderSetting({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const Spacer(),
            Text(
              '$value',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            activeTrackColor: AppColors.textPrimary,
            inactiveTrackColor: AppColors.progressTrack,
            thumbColor: AppColors.textPrimary,
          ),
          child: Slider(
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max - min,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
      ],
    );
  }
}

class _StatusDot extends StatelessWidget {
  final bool ok;
  final String label;

  const _StatusDot({required this.ok, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: ok ? AppColors.success : AppColors.error,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}
