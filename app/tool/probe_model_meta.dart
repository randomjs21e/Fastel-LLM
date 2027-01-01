// ignore_for_file: avoid_print
// GGUF metadata probe only (no CUDA compute) — safe on battery.
import 'dart:io';
import 'package:fastel_core/fastel_core.dart';

Future<void> main(List<String> args) async {
  for (final path in args) {
    if (!File(path).existsSync()) {
      print('MISSING $path');
      continue;
    }
    final info = await FastelEngine.probe(path);
    print(
      '${path.split(RegExp(r'[\\/]')).last}: arch=${info.arch} '
      'layers=${info.layers} embed=${info.embeddingSize} heads=${info.heads} '
      'kvHeads=${info.kvHeads} experts=${info.experts} '
      'ctxTrain=${info.trainContext} fileBytes=${info.fileBytes} '
      'isMoE=${info.isMoE}',
    );
  }
  exit(0);
}
