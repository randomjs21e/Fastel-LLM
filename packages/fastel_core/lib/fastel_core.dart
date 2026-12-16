/// FastelCore — the native inference engine behind the Fastel app.
///
/// ```dart
/// final engine = await FastelEngine.open('D:/models/model.gguf');
/// await for (final piece in engine.chat([ChatMessage.user('Salam!')])) {
///   stdout.write(piece);
/// }
/// await engine.dispose();
/// ```
library;

export 'src/engine.dart';
