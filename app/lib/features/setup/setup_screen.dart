import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/model_store.dart';
import '../../core/device_advisor.dart';
import '../../core/theme/palette.dart';
import '../widgets/fastel_logo.dart';

/// First-run welcome: scans the device, explains what will run comfortably and
/// lets the user start with one click. No jargon, no hidden choices.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  bool _starting = false;

  Future<void> _start(AppState state, InstalledModel? model) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (model != null) {
        await state.openModel(model);
      }
    } finally {
      state.settings.update((s) => s.onboarded = true);
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final device = state.device;
    final recommended = DeviceAdvisor.recommended(device);
    final installed = state.store.models.where(
      (m) => m.fileName == recommended.fileName,
    );
    final hasRecommended = installed.isNotEmpty;
    final installedModel = hasRecommended ? installed.first : null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [FastelLogo(size: 64)],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Fastel LLM-ə xoş gəlmisiniz',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Telefonunuzda və ya kompüterinizdə işləyən süni intellekt. '
                    'Söhbətlər cihazda qalır; internet yalnız model yükləmək '
                    'üçün lazımdır.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: FastelPalette.muted,
                          height: 1.5,
                        ),
                  ),
                  const SizedBox(height: 24),
                  _Card(
                    title: 'Cihazınız',
                    icon: Icons.laptop_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DeviceAdvisor.deviceTitle(device),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DeviceAdvisor.deviceSummary(device),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: FastelPalette.muted,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Card(
                    title: 'Sizin üçün tövsiyə',
                    icon: Icons.auto_awesome_rounded,
                    accent: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                recommended.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            _Pill(
                              text: DeviceAdvisor.verdictLabel(device, recommended),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          DeviceAdvisor.recommendationReason(device, recommended),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: FastelPalette.muted,
                                height: 1.45,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          hasRecommended
                              ? 'Model artıq cihazınızdadır — başlaya bilərsiniz.'
                              : 'Modeli Modellər bölməsindən bir kliklə yükləyə bilərsiniz.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: hasRecommended
                                    ? FastelPalette.success
                                    : FastelPalette.muted,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: _starting
                        ? null
                        : () => _start(state, installedModel),
                    child: _starting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Başla'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Söhbətlər cihazda qalır; internet yalnız model yükləmək '
                    'üçün lazımdır.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: FastelPalette.muted,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.icon,
    required this.child,
    this.accent = false,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent
              ? FastelPalette.primary.withValues(alpha: 0.35)
              : FastelPalette.stroke,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: FastelPalette.primary),
              const SizedBox(width: 6),
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: FastelPalette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: FastelPalette.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
