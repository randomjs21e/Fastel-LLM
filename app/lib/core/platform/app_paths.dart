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

  /// Folder holding `models/`, `chats/` and `settings.json`.
  static Directory get dataDir {
    final cached = _dataDir;
    if (cached != null) return cached;
    throw StateError('AppPaths.init() must be awaited first');
  }

  static Directory get modelsDir =>
      Directory('${dataDir.path}${Platform.pathSeparator}models');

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
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [modelsDir.path]);
    } else if (Platform.isMacOS) {
      await Process.start('open', [modelsDir.path]);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [modelsDir.path]);
    }
  }
}
