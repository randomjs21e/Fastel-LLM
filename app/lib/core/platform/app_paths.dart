import 'dart:io';

import 'package:flutter/services.dart';

/// Platform-correct locations for models, conversations and settings.
///
/// We resolve these ourselves instead of pulling in `path_provider`: the only
/// platform that cannot answer from `Platform.environment` is Android, and the
/// app's own `MainActivity` exposes that over a one-method channel.
abstract final class AppPaths {
  static const _channel = MethodChannel('ai.fastel/system');

  static Directory? _dataDir;
  static bool _debugDataDir = false;

  static const _windowsProjectRoot = r'D:\Fastel';

  /// Test hook: overrides the resolved app data folder.
  static void debugSetDataDir(Directory dir) {
    _dataDir = dir;
    _debugDataDir = true;
  }

  /// Folder holding `chats/` and `settings.json`.
  static Directory get dataDir {
    final cached = _dataDir;
    if (cached != null) return cached;
    throw StateError('AppPaths.init() must be awaited first');
  }

  static Directory get modelsDir {
    if (!_debugDataDir &&
        Platform.isWindows &&
        Directory(_windowsProjectRoot).existsSync()) {
      return Directory('$_windowsProjectRoot\\models');
    }
    return Directory('${dataDir.path}${Platform.pathSeparator}models');
  }

  static Directory get chatsDir =>
      Directory('${dataDir.path}${Platform.pathSeparator}chats');

  static File get settingsFile =>
      File('${dataDir.path}${Platform.pathSeparator}settings.json');

  static File get modelIndexFile =>
      File('${modelsDir.path}${Platform.pathSeparator}index.json');

  /// Metadata for a download that should resume after a restart.
  static File get pendingDownloadFile =>
      File('${dataDir.path}${Platform.pathSeparator}pending-download.json');

  /// Saved benchmark results shown in the Benchmark tab.
  static File get benchmarksFile =>
      File('${dataDir.path}${Platform.pathSeparator}benchmarks.json');

  /// Must be called once, before `runApp`.
  static Future<void> init() async {
    final dir = await _resolveDataDir();
    _dataDir = await dir.create(recursive: true);
    await modelsDir.create(recursive: true);
    await chatsDir.create(recursive: true);
  }

  static Future<Directory> _resolveDataDir() async {
    final env = Platform.environment;
    if (Platform.isAndroid) {
      final path = await _channel.invokeMethod<String>('appSupportDir');
      if (path == null || path.isEmpty) {
        throw StateError('Android did not report an app support directory');
      }
      return Directory(path);
    }
    if (Platform.isWindows) {
      if (Directory(_windowsProjectRoot).existsSync()) {
        return Directory('$_windowsProjectRoot\\data');
      }
      final appData = env['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return Directory('$appData\\Fastel');
      }
      return Directory('${env['USERPROFILE'] ?? '.'}\\Fastel');
    }
    if (Platform.isMacOS) {
      return Directory('${env['HOME']}/Library/Application Support/Fastel');
    }
    final xdg = env['XDG_DATA_HOME'];
    if (xdg != null && xdg.isNotEmpty) return Directory('$xdg/fastel');
    return Directory('${env['HOME'] ?? '.'}/.local/share/fastel');
  }

  /// Opens the models folder in the desktop file manager. No-op on Android.
  static Future<void> openModelsFolder() async {
    await openInSystem(modelsDir.path);
  }

  /// Opens a file or folder in the platform's default viewer/file manager.
  static Future<void> openInSystem(String path) async {
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [path]);
    } else if (Platform.isMacOS) {
      await Process.start('open', [path]);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [path]);
    }
  }

  /// Shares plain text via Android's share sheet; on desktop writes a file and opens it.
  static Future<bool> shareText(String text, {String subject = 'Fastel LLM'}) async {
    if (Platform.isAndroid) {
      await _channel.invokeMethod('shareText', {'text': text, 'subject': subject});
      return true;
    }
    final f = File('${Directory.systemTemp.path}${Platform.pathSeparator}fastel_note_${DateTime.now().millisecondsSinceEpoch}.md');
    await f.writeAsString(text);
    await openInSystem(f.path);
    return true;
  }

  /// Saves text into the Fastel agent sandbox and returns the file.
  static Future<File> saveSandboxText(String fileName, String content) async {
    final safe = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final dir = Directory('${dataDir.path}${Platform.pathSeparator}agent_files');
    await dir.create(recursive: true);
    final f = File('${dir.path}${Platform.pathSeparator}$safe');
    await f.writeAsString(content);
    return f;
  }
}
