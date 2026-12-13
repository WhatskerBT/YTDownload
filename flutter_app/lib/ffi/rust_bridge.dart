import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';

typedef _InitNative = Int32 Function(Pointer<Utf8>);
typedef _InitDart = int Function(Pointer<Utf8>);

typedef _GetStringNative = Pointer<Utf8> Function();
typedef _GetStringDart = Pointer<Utf8> Function();

typedef _TakeStringReturnIntNative = Int32 Function(Pointer<Utf8>);
typedef _TakeStringReturnIntDart = int Function(Pointer<Utf8>);

typedef _TakeStringReturnStringNative = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _TakeStringReturnStringDart = Pointer<Utf8> Function(Pointer<Utf8>);

typedef _EnqueueNative = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _EnqueueDart = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _PickFolderNative = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _PickFolderDart = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _NoArgReturnIntNative = Int32 Function();
typedef _NoArgReturnIntDart = int Function();

typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);

class RustBridge {
  RustBridge._(this._lib) {
    _init = _lib.lookupFunction<_InitNative, _InitDart>('ytd_init');
    _getSettings = _lib.lookupFunction<_GetStringNative, _GetStringDart>('ytd_get_settings');
    _saveSettings = _lib.lookupFunction<_TakeStringReturnIntNative, _TakeStringReturnIntDart>('ytd_save_settings');
    _enqueue = _lib.lookupFunction<_EnqueueNative, _EnqueueDart>('ytd_enqueue');
    _expandUrl = _lib.lookupFunction<_TakeStringReturnStringNative, _TakeStringReturnStringDart>('ytd_expand_url');
    _getQueueSnapshot = _lib.lookupFunction<_GetStringNative, _GetStringDart>('ytd_get_queue_snapshot');
    _cancelTask = _lib.lookupFunction<_TakeStringReturnIntNative, _TakeStringReturnIntDart>('ytd_cancel_task');
    _retryTask = _lib.lookupFunction<_TakeStringReturnIntNative, _TakeStringReturnIntDart>('ytd_retry_task');
    _removeTask = _lib.lookupFunction<_TakeStringReturnIntNative, _TakeStringReturnIntDart>('ytd_remove_task');
    _clearCompleted = _lib.lookupFunction<_NoArgReturnIntNative, _NoArgReturnIntDart>('ytd_clear_completed');
    _getEngineStatus = _lib.lookupFunction<_GetStringNative, _GetStringDart>('ytd_get_engine_status');
    _pickFolder = _lib.lookupFunction<_PickFolderNative, _PickFolderDart>('ytd_pick_folder');
    _shutdown = _lib.lookupFunction<_NoArgReturnIntNative, _NoArgReturnIntDart>('ytd_shutdown');
    _freeString = _lib.lookupFunction<_FreeStringNative, _FreeStringDart>('ytd_free_string');
  }

  final DynamicLibrary _lib;

  late final _InitDart _init;
  late final _GetStringDart _getSettings;
  late final _TakeStringReturnIntDart _saveSettings;
  late final _EnqueueDart _enqueue;
  late final _TakeStringReturnStringDart _expandUrl;
  late final _GetStringDart _getQueueSnapshot;
  late final _TakeStringReturnIntDart _cancelTask;
  late final _TakeStringReturnIntDart _retryTask;
  late final _TakeStringReturnIntDart _removeTask;
  late final _NoArgReturnIntDart _clearCompleted;
  late final _GetStringDart _getEngineStatus;
  late final _PickFolderDart _pickFolder;
  late final _NoArgReturnIntDart _shutdown;
  late final _FreeStringDart _freeString;

  static RustBridge? _instance;

  static RustBridge get instance {
    if (_instance != null) return _instance!;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final dllCandidates = [
      p.join(exeDir, 'ytdownload_core.dll'),
      p.normalize(p.join(exeDir, '..', '..', '..', '..', '..', '..', 'rust_core', 'target', 'release', 'ytdownload_core.dll')),
      p.normalize(p.join(Directory.current.path, '..', 'rust_core', 'target', 'release', 'ytdownload_core.dll')),
      p.normalize(p.join(Directory.current.path, 'rust_core', 'target', 'release', 'ytdownload_core.dll')),
    ];

    DynamicLibrary? lib;
    try {
      lib = DynamicLibrary.open('ytdownload_core.dll');
    } catch (_) {
      for (final candidate in dllCandidates) {
        if (File(candidate).existsSync()) {
          lib = DynamicLibrary.open(candidate);
          break;
        }
      }
    }
    lib ??= DynamicLibrary.open('ytdownload_core.dll');

    final bridge = RustBridge._(lib);
    bridge.init(exeDir);
    _instance = bridge;
    return bridge;
  }

  String _consumeCString(Pointer<Utf8> ptr) {
    if (ptr == nullptr) return '';
    try {
      return ptr.toDartString();
    } finally {
      _freeString(ptr);
    }
  }

  void init(String exeDir) {
    final ptr = exeDir.toNativeUtf8();
    try {
      _init(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  AppSettings getSettings() {
    final raw = _consumeCString(_getSettings());
    if (raw.isEmpty) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  bool saveSettings(AppSettings settings) {
    final ptr = jsonEncode(settings.toJson()).toNativeUtf8();
    try {
      return _saveSettings(ptr) == 0;
    } finally {
      calloc.free(ptr);
    }
  }

  String enqueue(String url, String saveDir) {
    final urlPtr = url.toNativeUtf8();
    final dirPtr = saveDir.toNativeUtf8();
    try {
      return _consumeCString(_enqueue(urlPtr, dirPtr));
    } finally {
      calloc.free(urlPtr);
      calloc.free(dirPtr);
    }
  }

  List<String> expandUrl(String url) {
    final urlPtr = url.toNativeUtf8();
    try {
      final raw = _consumeCString(_expandUrl(urlPtr));
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toList();
      }
      return [url];
    } catch (_) {
      return [url];
    } finally {
      calloc.free(urlPtr);
    }
  }

  List<DownloadTask> getQueueSnapshot() {
    final raw = _consumeCString(_getQueueSnapshot());
    if (raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(DownloadTask.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void cancelTask(String id) {
    final ptr = id.toNativeUtf8();
    try {
      _cancelTask(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void retryTask(String id) {
    final ptr = id.toNativeUtf8();
    try {
      _retryTask(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void removeTask(String id) {
    final ptr = id.toNativeUtf8();
    try {
      _removeTask(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void clearCompleted() {
    _clearCompleted();
  }

  EngineStatus getEngineStatus() {
    final raw = _consumeCString(_getEngineStatus());
    if (raw.isEmpty) return const EngineStatus();
    try {
      return EngineStatus.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const EngineStatus();
    }
  }

  String? pickFolder({String? title, String? initialDir}) {
    final titlePtr = (title ?? '').toNativeUtf8();
    final dirPtr = (initialDir ?? '').toNativeUtf8();
    try {
      final result = _consumeCString(_pickFolder(titlePtr, dirPtr));
      return result.isEmpty ? null : result;
    } finally {
      calloc.free(titlePtr);
      calloc.free(dirPtr);
    }
  }

  void shutdown() {
    _shutdown();
  }
}

String? _pickFolderInIsolate(String title, String initialDir) {
  return RustBridge.instance.pickFolder(title: title, initialDir: initialDir);
}

List<String> _expandUrlInIsolate(String url) {
  return RustBridge.instance.expandUrl(url);
}

Future<String?> pickFolderAsync({String? title, String? initialDir}) {
  final t = title ?? '';
  final d = initialDir ?? '';
  return Isolate.run(() => _pickFolderInIsolate(t, d));
}

Future<List<String>> expandUrlAsync(String url) {
  return Isolate.run(() => _expandUrlInIsolate(url));
}

Future<void> openInExplorer({required String saveDir, String? outputFile}) async {
  if (outputFile != null && outputFile.isNotEmpty && File(outputFile).existsSync()) {
    await Process.run('explorer.exe', ['/select,$outputFile']);
    return;
  }
  if (saveDir.isNotEmpty && Directory(saveDir).existsSync()) {
    await Process.run('explorer.exe', [saveDir]);
  }
}
