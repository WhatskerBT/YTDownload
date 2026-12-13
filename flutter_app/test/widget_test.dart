import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/models/models.dart';

void main() {
  test('AppSettings default and JSON roundtrip', () {
    const defaults = AppSettings();
    expect(defaults.askFolderPerVideo, isTrue);
    expect(defaults.maxResolution, '720');
    expect(defaults.concurrentFragments, 8);

    final json = defaults.copyWith(mode: 'audio', audioFormat: 'flac').toJson();
    final parsed = AppSettings.fromJson(json);
    expect(parsed.mode, 'audio');
    expect(parsed.audioFormat, 'flac');
    expect(parsed.askFolderPerVideo, isTrue);
  });

  test('DownloadTask status parsing', () {
    final task = DownloadTask.fromJson({
      'id': 't1',
      'url': 'https://youtu.be/abc',
      'save_dir': r'C:\Videos',
      'status': 'downloading',
      'progress': 42.5,
    });
    expect(task.status, TaskStatus.downloading);
    expect(task.status.isActive, isTrue);
    expect(task.progress, 42.5);
  });
}
