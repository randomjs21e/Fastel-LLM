import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/platform/app_paths.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../widgets/fastel_logo.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _kVersion = '0.3.0';

  final _hfController = TextEditingController();
  bool _hfInitialized = false;
  bool _obscureToken = true;
  bool _reloadNeeded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hfInitialized) {
      _hfController.text = AppScope.read(context).settings.hfToken;
      _hfInitialized = true;
    }
  }

  @override
  void dispose() {
    _hfController.dispose();
    super.dispose();
  }

  void _markReloadNeeded() {
    if (!_reloadNeeded) setState(() => _reloadNeeded = true);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final settings = state.settings;
    final theme = Theme.of(context);
    final device = state.device;
    final loadedModel = state.chat.isLoaded ? state.chat.model : null;

    return Scaffold(
      backgroundColor: FastelPalette.voidBg,
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Section(
                    title: 'Performans',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'RAM limiti',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Edge0 aşağı-RAM rejimi modelin işlək yaddaşını bu hədlə '
                          'məhdudlaşdırır. Avtomatik seçim cihazın RAM-ına görə '
                          'tənzimlənir. Limitsiz rejim daha sürətlidir, amma daha çox '
                          'RAM istifadə edir.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _OptionChips<int>(
                          options: const [
                            (0, 'Avtomatik', Icons.auto_awesome_rounded),
                            (1536, '1.5 GB', Icons.memory_rounded),
                            (2048, '2 GB', Icons.memory_rounded),
                            (3072, '3 GB', Icons.memory_rounded),
                            (-1, 'Limitsiz', Icons.flash_on_rounded),
                          ],
                          selected: settings.memoryBudgetMb,
                          onSelected: (v) {
                            settings.update((s) => s.memoryBudgetMb = v);
                            _markReloadNeeded();
                          },
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Kontekst pəncərəsi',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _OptionChips<int>(
                          options: const [
                            (0, 'Avtomatik (8K)', Icons.auto_awesome_rounded),
                            (2048, '2K', Icons.data_object_rounded),
                            (4096, '4K', Icons.data_object_rounded),
                            (8192, '8K', Icons.data_object_rounded),
                          ],
                          selected: settings.contextLength,
                          onSelected: (v) {
                            settings.update((s) => s.contextLength = v);
                            _markReloadNeeded();
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Text(
                              'Yaradıcılıq (temperature)',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              settings.temperature.toStringAsFixed(2),
                              style: FastelText.mono.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                        Slider(
                          value: settings.temperature.clamp(0.0, 1.5),
                          min: 0.0,
                          max: 1.5,
                          divisions: 30,
                          label: settings.temperature.toStringAsFixed(2),
                          onChanged: (v) {
                            settings.update((s) => s.temperature = v);
                          },
                        ),
                        Text(
                          'Aşağı = daha dəqiq və sabit, yuxarı = daha yaradıcı. '
                          'Temperatur dərhal tətbiq olunur; RAM limiti və kontekst '
                          'isə model yenidən yükləndikdə qüvvəyə minir.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        if (_reloadNeeded && loadedModel != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FastelPalette.surfaceHigh,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: FastelPalette.accent.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.warning_amber_rounded,
                                      size: 16,
                                      color: FastelPalette.accent,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'RAM limiti və kontekst dəyişiklikləri '
                                        'model yenidən yükləndikdə qüvvəyə minir. '
                                        'Temperatur dərhal tətbiq olunur.',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: FastelPalette.muted,
                                          height: 1.45,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final model = state.chat.model;
                                    if (model == null) return;
                                    await state.openModel(model);
                                    if (mounted) {
                                      setState(() => _reloadNeeded = false);
                                    }
                                  },
                                  icon: const Icon(Icons.refresh_rounded, size: 17),
                                  label: const Text('Modeli yenidən yüklə'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Modellər və yaddaş',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppPaths.modelsDir.path,
                          style: FastelText.mono.copyWith(
                            fontSize: 11.5,
                            color: FastelPalette.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  await AppPaths.openModelsFolder();
                                } catch (_) {}
                              },
                              icon: const Icon(Icons.folder_open_rounded, size: 17),
                              label: const Text('Qovluğu aç'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () {
                                state.benchmarks.clear();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Benchmark tarixçəsi təmizləndi')),
                                );
                              },
                              icon: const Icon(Icons.delete_outline_rounded, size: 17),
                              label: const Text('Benchmark tarixçəsini sil'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          DeviceAdvisorText.deviceLine(device),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Hugging Face token',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gemma kimi qapalı (gated) modelləri yükləmək üçün '
                          'lazımdır. Token yalnız bu cihazda, ayarlar faylında '
                          'saxlanılır; başqa yerə göndərilmir.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: FastelPalette.surfaceHigh,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: FastelPalette.stroke),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _hfController,
                                  obscureText: _obscureToken,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 12.5,
                                  ),
                                  decoration: const InputDecoration(
                                    hintText: 'hf_...',
                                    hintStyle: TextStyle(
                                      color: FastelPalette.muted,
                                      fontSize: 12.5,
                                    ),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding:
                                        EdgeInsets.symmetric(vertical: 12),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: _obscureToken
                                    ? 'Tokeni göstər'
                                    : 'Tokeni gizlət',
                                onPressed: () => setState(
                                  () => _obscureToken = !_obscureToken,
                                ),
                                icon: Icon(
                                  _obscureToken
                                      ? Icons.visibility_rounded
                                      : Icons.visibility_off_rounded,
                                  size: 18,
                                  color: FastelPalette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: () {
                              final token = _hfController.text.trim();
                              settings.update((s) => s.hfToken = token);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Hugging Face token yadda saxlanıldı',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.save_rounded, size: 17),
                            label: const Text('Tokeni saxla'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Agent rejimi',
                    child: Text(
                      'Söhbət ekranının yuxarısındakı "Agent" düyməsi ilə lokal agent '
                      'rejimini açıb-söndürmək olar. Aktiv olduqda model sistem məlumatını '
                      'oxuya, ev qovluğundakı faylları siyahıya ala, mətn fayllarını oxuya, '
                      'agent qovluğuna fayl yaza bilər (write_file sandbox-dır). '
                      'run_python Python-u agent qovluğunda işlədir (20 saniyə limit); '
                      'bu, əməliyyat sistemi səviyyəsində sandbox deyil. Bütün əməliyyatlar '
                      'bu cihazda gedir.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: FastelPalette.muted,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Haqqında',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FastelWordmark(logoSize: 34),
                        const SizedBox(height: 12),
                        Text(
                          'Fastel LLM — cihazınızda tam offline işləyən süni intellekt '
                          'tətbiqi. Mühərrik: FastelCore (llama.cpp + Edge0 aşağı-RAM '
                          'rejimi). Modellər: Gemma 3 4B (4 GB+), Edge0-8B-A1B (8 GB+). '
                          'Lokal agent alətləri də daxildir. Söhbətlər cihazda qalır; '
                          'internet yalnız model yükləmək üçün lazımdır. Heç bir mesaj '
                          'və ya fayl internetə göndərilmir.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Text(
                              'Versiya',
                              style: TextStyle(fontSize: 12, color: FastelPalette.muted),
                            ),
                            const Spacer(),
                            Text(
                              _kVersion,
                              style: FastelText.mono.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Lisenziyalar: tətbiq Apache-2.0 · llama.cpp MIT · '
                          'Edge0 Apache-2.0 · Gemma Terms of Use',
                          style: TextStyle(fontSize: 11, color: FastelPalette.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DeviceAdvisorText {
  static String deviceLine(dynamic device) =>
      'Cihaz: ${device.cpuCores} nüvə · ${(device.ramTotalBytes / (1 << 30)).toStringAsFixed(0)} GB RAM';
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: FastelPalette.muted,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _OptionChips<T> extends StatelessWidget {
  const _OptionChips({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<(T, String, IconData)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          Material(
            color: option.$1 == selected
                ? FastelPalette.primary.withValues(alpha: 0.12)
                : FastelPalette.surfaceHigh,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelected(option.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: option.$1 == selected
                        ? FastelPalette.primary.withValues(alpha: 0.50)
                        : FastelPalette.stroke,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(option.$3, size: 15, color: FastelPalette.muted),
                    const SizedBox(width: 6),
                    Text(
                      option.$2,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: option.$1 == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
