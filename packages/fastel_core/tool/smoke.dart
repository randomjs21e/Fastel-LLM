/// Developer smoke test for the FFI layer.
///
/// Runs outside the UI so a broken ABI or a bad model is reported without
/// having to launch the whole app:
///
/// ```sh
/// dart run tool/smoke.dart <model.gguf> [prompt]
/// ```
///
/// The native library is resolved by the OS loader, so run it from a folder
/// that contains `fastel_core.dll` (the desktop bundle does).
library;

import 'dart:io';

import 'package:fastel_core/fastel_core.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/smoke.dart <model.gguf> [prompt]');
    exitCode = 64;
    return;
  }

  final path = args.first;
  final prompt = args.length > 1 ? args[1] : 'Salam!';

  final device = await FastelEngine.deviceInfo(storagePath: path);
  stdout.writeln(
    'device: ${device.ramTotalGb} GB ram '
    '(${device.ramAvailableGb} GB free), ${device.cpuCores} cores, '
    'features: ${device.featureNames.join(", ")}',
  );

  final info = await FastelEngine.probe(path);
  stdout.writeln(
    'model: ${info.arch}, ${info.layers} layers, '
    '${info.experts} experts, ${info.fileBytes ~/ (1 << 20)} MB, '
    'dense ${info.denseBytes ~/ (1 << 20)} MB, '
    'experts ${info.expertBytes ~/ (1 << 20)} MB',
  );

  final plan = await FastelEngine.plan(path);
  stdout.writeln('plan: fits=${plan.fits}, ctx=${plan.info.contextLength}');

  final engine = await FastelEngine.open(path);
  stdout.writeln('engine opened');

  final started = DateTime.now();
  final buffer = StringBuffer();
  await for (final piece in engine.chat([ChatMessage.user(prompt)])) {
    buffer.write(piece);
    stdout.write(piece);
  }
  final elapsed = DateTime.now().difference(started).inMilliseconds;
  stdout.writeln('\n---');
  stdout.writeln('chars=${buffer.length} in ${elapsed}ms');

  final memory = await engine.memoryStats();
  stdout.writeln(
    'memory: rss=${memory.rssBytes ~/ (1 << 20)} MB, '
    'hot=${memory.hotBytes ~/ (1 << 20)} MB, '
    'hits=${memory.hotHits}, misses=${memory.hotMisses}',
  );

  await engine.dispose();
  stdout.writeln('done');
}
