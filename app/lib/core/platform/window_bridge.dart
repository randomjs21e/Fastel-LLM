import 'dart:io';

import 'package:flutter/services.dart';

/// Thin bridge to the native Win32 window controls used by the custom Windows
/// title bar. Safe no-ops in widget tests or when native runner is older.
abstract final class WindowBridge {
  static const MethodChannel _channel = MethodChannel('fastel/window');

  static Future<void> drag() => _call('drag');
  static Future<void> minimize() => _call('minimize');
  static Future<void> close() => _call('close');

  static Future<bool> toggleMaximize() async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('toggleMaximize') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isMaximized() async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('isMaximized') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> _call(String method) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Widget test or unregistered channel.
    } on PlatformException {
      // Window already closing / native side unavailable.
    }
  }
}
