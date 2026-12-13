import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../ffi/rust_bridge.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'queue_item_card.dart';
import 'settings_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _bridge = RustBridge.instance;
  final _urlController = TextEditingController();
  final _inputFocus = FocusNode();

  late AppSettings _settings;
  late EngineStatus _engineStatus;
  List<DownloadTask> _tasks = const [];
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycleListener;

  bool _inputFocused = false;
  bool _hasInput = false;
  bool _busyAdding = false;

  @override
  void initState() {
    super.initState();
    _settings = _bridge.getSettings();
    _engineStatus = _bridge.getEngineStatus();
    _tasks = _bridge.getQueueSnapshot();
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        _bridge.shutdown();
        return AppExitResponse.exit;
      },
    );

    _inputFocus.addListener(() {
      if (mounted) {
        setState(() => _inputFocused = _inputFocus.hasFocus);
      }
    });
    _urlController.addListener(() {
      final has = _urlController.text.trim().isNotEmpty;
      if (has != _hasInput && mounted) {
        setState(() => _hasInput = has);
      }
    });

    _startPolling();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (!mounted) return;
      final snapshot = _bridge.getQueueSnapshot();
      if (_tasksChanged(_tasks, snapshot)) {
        setState(() => _tasks = snapshot);
      }
    });
  }

  bool _tasksChanged(List<DownloadTask> a, List<DownloadTask> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.id != y.id ||
          x.status != y.status ||
          x.progress != y.progress ||
          x.title != y.title ||
          x.speed != y.speed ||
          x.eta != y.eta ||
          x.error != y.error) {
        return true;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _pollTimer?.cancel();
    _urlController.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  List<String> _extractUrls(String raw) {
    final matches = RegExp(r'https?://[^\s<>"\x27]+', caseSensitive: false)
        .allMatches(raw);
    final seen = <String>{};
    final result = <String>[];
    for (final m in matches) {
      final url = m.group(0)?.trim() ?? '';
      if (url.isNotEmpty && seen.add(url)) {
        result.add(url);
      }
    }
    return result;
  }

  bool _looksLikePlaylist(String url) {
    final lower = url.toLowerCase();
    return lower.contains('/playlist?') ||
        lower.contains('/playlist/') ||
        (lower.contains('list=') && !lower.contains('v='));
  }

  Future<void> _handlePasteShortcut() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.trim().isEmpty) return;
    await _handleAddRawText(text, clearField: false);
  }

  Future<void> _handleAddFromField() async {
    final text = _urlController.text;
    if (text.trim().isNotEmpty) {
      await _handleAddRawText(text, clearField: true);
      return;
    }

    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = data?.text ?? '';
    if (clipText.trim().isEmpty || _extractUrls(clipText).isEmpty) {
      _showToast('У буфері обміну немає посилання');
      return;
    }
    await _handleAddRawText(clipText, clearField: false);
  }

  Future<void> _pasteIntoField() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = data?.text ?? '';
    if (clipText.isEmpty) {
      _showToast('Буфер обміну порожній');
      return;
    }

    final value = _urlController.value;
    final selection = value.selection;
    final start =
        selection.isValid && selection.start >= 0 ? selection.start : value.text.length;
    final end =
        selection.isValid && selection.end >= 0 ? selection.end : value.text.length;
    final newText = value.text.replaceRange(start, end, clipText);
    _urlController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + clipText.length),
    );
    _inputFocus.requestFocus();
  }

  Future<void> _showInputContextMenu(Offset globalPosition) async {
    final value = _urlController.value;
    final hasText = value.text.isNotEmpty;
    final hasSelection = value.selection.isValid && !value.selection.isCollapsed;
    final selectedText = hasSelection
        ? value.text.substring(value.selection.start, value.selection.end)
        : value.text;

    final action = await showMenu<String>(
      context: context,
      color: AppColors.cardBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.borderSubtle),
      ),
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx + 1,
        globalPosition.dy + 1,
      ),
      items: [
        const PopupMenuItem<String>(
          value: 'paste',
          height: 36,
          child: Row(
            children: [
              Icon(Icons.content_paste_rounded, size: 16, color: AppColors.textPrimary),
              SizedBox(width: 10),
              Text('Вставити', style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'paste_add',
          height: 36,
          child: Row(
            children: [
              Icon(Icons.bolt_rounded, size: 16, color: AppColors.accent),
              SizedBox(width: 10),
              Text(
                'Вставити і завантажити',
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
              ),
            ],
          ),
        ),
        if (hasText) ...[
          const PopupMenuDivider(height: 8),
          const PopupMenuItem<String>(
            value: 'copy',
            height: 36,
            child: Row(
              children: [
                Icon(Icons.content_copy_rounded, size: 16, color: AppColors.textSecondary),
                SizedBox(width: 10),
                Text('Копіювати', style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
              ],
            ),
          ),
          const PopupMenuItem<String>(
            value: 'cut',
            height: 36,
            child: Row(
              children: [
                Icon(Icons.content_cut_rounded, size: 16, color: AppColors.textSecondary),
                SizedBox(width: 10),
                Text('Вирізати', style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
              ],
            ),
          ),
          const PopupMenuItem<String>(
            value: 'clear',
            height: 36,
            child: Row(
              children: [
                Icon(Icons.clear_rounded, size: 16, color: AppColors.textSecondary),
                SizedBox(width: 10),
                Text('Очистити', style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
              ],
            ),
          ),
        ],
      ],
    );

    if (!mounted || action == null) return;
    switch (action) {
      case 'paste':
        await _pasteIntoField();
        break;
      case 'paste_add':
        await _handlePasteShortcut();
        break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: selectedText));
        break;
      case 'cut':
        await Clipboard.setData(ClipboardData(text: selectedText));
        if (hasSelection) {
          final next = value.text.replaceRange(
            value.selection.start,
            value.selection.end,
            '',
          );
          _urlController.value = TextEditingValue(
            text: next,
            selection: TextSelection.collapsed(offset: value.selection.start),
          );
        } else {
          _urlController.clear();
        }
        break;
      case 'clear':
        _urlController.clear();
        break;
    }
  }

  Future<void> _handleAddRawText(String raw, {required bool clearField}) async {
    if (_busyAdding) return;
    final initialUrls = _extractUrls(raw);
    if (initialUrls.isEmpty) {
      _showToast('Вставте коректне посилання (http/https)');
      return;
    }

    if (clearField) {
      _urlController.clear();
    }

    setState(() => _busyAdding = true);

    try {
      // Expand any playlist URLs in a background isolate so UI stays snappy.
      final expandedUrls = <String>[];
      for (final url in initialUrls) {
        if (_looksLikePlaylist(url)) {
          final items = await expandUrlAsync(url);
          expandedUrls.addAll(items);
        } else {
          expandedUrls.add(url);
        }
      }

      if (expandedUrls.isEmpty) return;

      for (var i = 0; i < expandedUrls.length; i++) {
        if (!mounted) break;
        final url = expandedUrls[i];
        String? saveDir;

        if (_settings.askFolderPerVideo) {
          final initialDir = _resolveInitialDir();
          final title = expandedUrls.length > 1
              ? 'Куди зберегти відео (${i + 1} з ${expandedUrls.length})'
              : 'Оберіть папку для збереження відео';
          saveDir = await pickFolderAsync(
            title: title,
            initialDir: initialDir,
          );
          if (saveDir == null || saveDir.isEmpty) {
            continue;
          }
          _settings = _settings.copyWith(lastSaveDir: saveDir);
        } else {
          saveDir = _settings.defaultSaveDir;
        }

        _bridge.enqueue(url, saveDir);
        if (mounted) {
          setState(() {
            _tasks = _bridge.getQueueSnapshot();
          });
        }
      }

      _settings = _bridge.getSettings();
    } catch (e) {
      _showToast('Помилка додавання: $e');
    } finally {
      if (mounted) {
        setState(() => _busyAdding = false);
      }
    }
  }

  String? _resolveInitialDir() {
    if (_settings.lastSaveDir.isNotEmpty &&
        Directory(_settings.lastSaveDir).existsSync()) {
      return _settings.lastSaveDir;
    }
    if (_settings.defaultSaveDir.isNotEmpty &&
        Directory(_settings.defaultSaveDir).existsSync()) {
      return _settings.defaultSaveDir;
    }
    return null;
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
          ),
          backgroundColor: AppColors.topBarBg,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppColors.borderSubtle),
          ),
        ),
      );
  }

  void _openSettings() {
    _engineStatus = _bridge.getEngineStatus();
    showDialog<void>(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: _settings,
        engineStatus: _engineStatus,
        onChanged: (updated) {
          _bridge.saveSettings(updated);
          if (mounted) {
            setState(() => _settings = updated);
          }
        },
      ),
    );
  }

  void _toggleAskFolderQuick() {
    final next = _settings.copyWith(
      askFolderPerVideo: !_settings.askFolderPerVideo,
    );
    _bridge.saveSettings(next);
    setState(() => _settings = next);
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _tasks.where((t) => t.status.isActive).length;
    final hasFinished = _tasks.any((t) => t.status.isFinished);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): () {
          if (!_inputFocus.hasFocus) {
            _handlePasteShortcut();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: AppColors.canvasBg,
          body: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: _tasks.isEmpty
                    ? _buildEmptyState()
                    : _buildQueueList(activeCount, hasFinished),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final borderColor =
        _inputFocused ? AppColors.borderFocus : AppColors.borderPill;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.topBarBg,
        border: Border(
          bottom: BorderSide(color: AppColors.borderSubtle, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.inputBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onSecondaryTapDown: (details) =>
                          _showInputContextMenu(details.globalPosition),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _urlController,
                              focusNode: _inputFocus,
                              enableInteractiveSelection: true,
                              contextMenuBuilder: null,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13.5,
                              ),
                              cursorColor: AppColors.accent,
                              decoration: const InputDecoration(
                                hintText: 'Вставте посилання на відео або плейлист...',
                                hintStyle: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 13.5,
                                ),
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 11,
                                ),
                                isDense: true,
                              ),
                              onSubmitted: (_) => _handleAddFromField(),
                            ),
                          ),
                          if (_hasInput)
                            IconButton(
                              onPressed: _urlController.clear,
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: AppColors.textSecondary,
                              ),
                              splashRadius: 16,
                              padding: const EdgeInsets.all(4),
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              tooltip: 'Очистити',
                            ),
                          if (_hasInput) const SizedBox(width: 4),
                        ],
                      ),
                    ),
                  ),
                  Tooltip(
                    message: 'Додати посилання (або вставити з буфера обміну)',
                    child: Material(
                      color: _busyAdding
                          ? AppColors.accent.withValues(alpha: 0.7)
                          : AppColors.accent,
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(23),
                      ),
                      child: InkWell(
                        onTap: !_busyAdding ? _handleAddFromField : null,
                        hoverColor: AppColors.accentHover,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(23),
                        ),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          alignment: Alignment.center,
                          child: _busyAdding
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.accentText,
                                  ),
                                )
                              : const Text(
                                  'Додати',
                                  style: TextStyle(
                                    color: AppColors.accentText,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: 'Налаштування',
            child: Material(
              color: const Color(0xFF2B2828),
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                onTap: _openSettings,
                borderRadius: BorderRadius.circular(22),
                hoverColor: AppColors.cardHoverBg,
                child: const SizedBox(
                  width: 56,
                  height: 44,
                  child: Icon(
                    Icons.settings_outlined,
                    size: 20,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.arrow_upward_rounded,
              size: 62,
              color: AppColors.emptyIcon,
            ),
            const SizedBox(height: 12),
            const Text(
              'Черга порожня',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Додайте посилання на відео, щоб почати.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Text(
                _settings.askFolderPerVideo
                    ? 'Ctrl+V — вставити посилання та одразу обрати папку'
                    : 'Ctrl+V — миттєве завантаження у папку за замовчуванням',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQueueList(int activeCount, bool hasFinished) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            children: [
              Text(
                activeCount > 0
                    ? 'Активні: $activeCount  •  Всього: ${_tasks.length}'
                    : 'Завантажень: ${_tasks.length}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: _toggleAskFolderQuick,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _settings.askFolderPerVideo
                            ? Icons.create_new_folder_outlined
                            : Icons.folder_outlined,
                        size: 13,
                        color: _settings.askFolderPerVideo
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _settings.askFolderPerVideo
                            ? 'Питати папку: Увімк.'
                            : 'Питати папку: Вимк.',
                        style: TextStyle(
                          color: _settings.askFolderPerVideo
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (hasFinished) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    _bridge.clearCompleted();
                    setState(() => _tasks = _bridge.getQueueSnapshot());
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Очистити завершені',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            itemCount: _tasks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final task = _tasks[index];
              return QueueItemCard(
                key: ValueKey(task.id),
                task: task,
                onOpenFolder: () => openInExplorer(
                  saveDir: task.saveDir,
                  outputFile: task.outputFile,
                ),
                onCancel: () {
                  _bridge.cancelTask(task.id);
                  setState(() => _tasks = _bridge.getQueueSnapshot());
                },
                onRetry: () {
                  _bridge.retryTask(task.id);
                  setState(() => _tasks = _bridge.getQueueSnapshot());
                },
                onRemove: () {
                  _bridge.removeTask(task.id);
                  setState(() => _tasks = _bridge.getQueueSnapshot());
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
