/// Human-readable sizes and counts used across the catalogue, chat metrics and
/// the device panel.
library;

const List<String> _units = ['B', 'KB', 'MB', 'GB', 'TB'];

/// `1.8 GB`, `742 MB`, `0 B`.
String formatBytes(int bytes, {int decimals = 1}) {
  if (bytes <= 0) return '0 B';
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < _units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit <= 1 ? 0 : decimals;
  return '${value.toStringAsFixed(digits)} ${_units[unit]}';
}

/// Compact form for tight rows: `1.8G`, `742M`, `96K`.
String formatBytesShort(int bytes) {
  if (bytes <= 0) return '0';
  var value = bytes.toDouble();
  const short = ['B', 'K', 'M', 'G', 'T'];
  var unit = 0;
  while (value >= 1024 && unit < short.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit <= 1 ? 0 : 1;
  return '${value.toStringAsFixed(digits)}${short[unit]}';
}

/// `4096` → `4k`, `131072` → `128k`.
String formatContext(int tokens) {
  if (tokens <= 0) return 'auto';
  if (tokens < 1024) return '$tokens';
  final k = tokens / 1024;
  return '${k == k.roundToDouble() ? k.round() : k.toStringAsFixed(1)}k';
}

/// `1.8` → `1.8B`, `0` → `—`.
String formatParams(int parameters) {
  if (parameters <= 0) return '—';
  final b = parameters / 1e9;
  if (b >= 10) return '${b.toStringAsFixed(0)}B';
  return '${b.toStringAsFixed(1)}B';
}

/// Binary megabytes per second, for the download row.
String formatRate(int bytesPerSecond) =>
    '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s';

/// `01:23` for long downloads; `12s` for short waits.
String formatDuration(Duration d) {
  if (d.inSeconds < 60) return '${d.inSeconds}s';
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
