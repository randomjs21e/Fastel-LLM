import 'package:material_ui/material_ui.dart';

import '../../core/theme/palette.dart';

/// Deterministic neutral avatar for a model repository.
///
/// The grey pair is derived from the repository id so a model keeps the same
/// avatar across sessions, the catalogue and the picker sheet.
class ModelAvatar extends StatelessWidget {
  const ModelAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.repoId = '',
  });

  final String name;
  final String repoId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final seed = (repoId.isEmpty ? name : repoId).toLowerCase();
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final pair =
        FastelPalette.avatarGradients[hash % FastelPalette.avatarGradients.length];
    final initial = _initial(name);

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pair,
        ),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          height: 1,
        ),
      ),
    );
  }

  static String _initial(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[-_.]GGUF$', caseSensitive: false), '')
        .trim();
    if (cleaned.isEmpty) return 'F';
    final first = cleaned.split(RegExp(r'[\s\-_]')).first;
    return first.isEmpty ? 'F' : first.substring(0, 1).toUpperCase();
  }
}
