import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/engagement.dart';
import '../../core/platform/app_paths.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../widgets/app_toast.dart';
import '../widgets/fastel_logo.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _kVersion = '0.3.0';

  final _hfController = TextEditingController();
  final _memoryController = TextEditingController();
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
    _memoryController.dispose();
    super.dispose();
  }

  void _markReloadNeeded() {
    if (!_reloadNeeded) setState(() => _reloadNeeded = true);
  }

  void _addMemory(AppState state) {
    final text = _memoryController.text.trim();
    if (text.isEmpty) return;
    state.addMemory(text);
    _memoryController.clear();
    showAppToast(context, 'Yaddaşa əlavə olundu');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final settings = state.settings;
    final theme = Theme.of(context);
    final device = state.device;
    final loadedModel = state.chat.isLoaded ? state.chat.model : null;

    return Scaffold(
      backgroundColor: context.bg,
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
                    title: 'Görünüş',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _OptionChips<ThemeMode>(
                          options: const [
                            (
                              ThemeMode.dark,
                              'Qaranlıq',
                              Icons.dark_mode_outlined,
                            ),
                            (
                              ThemeMode.light,
                              'İşıqlı',
                              Icons.light_mode_outlined,
                            ),
                            (
                              ThemeMode.system,
                              'Sistem',
                              Icons.brightness_auto_outlined,
                            ),
                          ],
                          selected: settings.themeMode,
                          onSelected: (mode) =>
                              settings.update((s) => s.themeMode = mode),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Yaddaş · AI sizi xatırlasın',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Buraya yazdığınız faktlar (ad, üstünlüklər, iş üslubu) '
                          'bütün yeni söhbətlərdə modelə verilir. Söhbətdə '
                          'istənilən mesajın altındakı əlfəcin düyməsi ilə də '
                          'yaddaşa əlavə etmək olar.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (settings.memories.isEmpty)
                          Text(
                            'Hələ yaddaş yoxdur.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: FastelPalette.muted,
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final m in settings.memories)
                                InputChip(
                                  label: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 320,
                                    ),
                                    child: Text(
                                      m,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  onDeleted: () => state.removeMemory(m),
                                  deleteIcon: const Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                  ),
                                ),
                            ],
                          ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: context.fill,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: context.line),
                                ),
                                child: TextField(
                                  controller: _memoryController,
                                  onSubmitted: (_) => _addMemory(state),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontSize: 13,
                                  ),
                                  decoration: const InputDecoration(
                                    hintText:
                                        'Məsələn: Adım Rüstəmdir, qısa cavabları sevirəm',
                                    hintStyle: TextStyle(
                                      color: FastelPalette.muted,
                                      fontSize: 12.5,
                                    ),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: () => _addMemory(state),
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: const Text('Əlavə et'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Sistem promptu (persona)',
                    child: Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: settings.systemPromptEnabled,
                        onChanged: (v) =>
                            settings.update((s) => s.systemPromptEnabled = v),
                        title: const Text('Sistem promptu göndərilsin'),
                        subtitle: const Text(
                          'Söndürsən, modelə nə persona, nə də yaddaş mətni '
                          'getmir — saf baza modelin öz cavabı test olunur. '
                          'Agent rejimində alət təlimatları yenə əlavə olunur '
                          '(alətlər işləməsə Agent mənasız olar).',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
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
                          'RAM limiti yalnız streaming rejimli MoE modellərinə '
                          'təsir edir. Sıx (dense) modellər (məs. Qwen2.5-7B, '
                          'Gemma 4 E2B) VRAM-a tam yerləşir — limiti dəyişmək '
                          'onların sürətini dəyişmir. Avtomatik rejim cihazın '
                          'RAM-ına görə seçir.',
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
                        const SizedBox(height: 12),
                        Text(
                          'MoE ekspertləri — CPU payı (30B+ modellər üçün)',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Böyük MoE modellərində (Qwen3-30B-A3B, GLM-4.7-Flash, '
                          'Qwen3-Next-80B-A3B, gpt-oss-120b və s.) '
                          'ekspertlərin bir hissəsi GPU-da VRAM keşindən, qalanı isə '
                          'paralel olaraq CPU-da hesablanır. Bu pay CPU-nun nə qədər '
                          'iş görəcəyini təyin edir — sıx (dense) modellərə təsir etmir. '
                          'Dəyişiklik modeli yenidən yükləməklə qüvvəyə minir.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _OptionChips<int>(
                          options: const [
                            (0, '0% — yalnız GPU', Icons.memory_rounded),
                            (35, '35%', Icons.tune_rounded),
                            (50, '50% (tövsiyə)', Icons.balance_rounded),
                            (70, '70% — daha çox CPU', Icons.developer_board_rounded),
                          ],
                          selected: (settings.moeCacheCpuShare * 100).round(),
                          onSelected: (v) {
                            settings.update(
                              (s) => s.moeCacheCpuShare = v / 100.0,
                            );
                            _markReloadNeeded();
                          },
                        ),
                        const SizedBox(height: 12),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: settings.thinkingEnabled,
                            onChanged: (v) {
                              settings.update((s) => s.thinkingEnabled = v);
                              _markReloadNeeded();
                            },
                            title: const Text('Düşünmə rejimi (thinking)'),
                            subtitle: const Text(
                              'Model cavabdan əvvəl düşünür — riyaziyyat və məntiq '
                              'suallarında daha yaxşıdır, amma cavab bir az gecikir. '
                              'Gemma 3n-də trigger, Qwen modellərində qısa addım '
                              'təlimatı, digər modellərdə template ilə işləyir.',
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: settings.turboSpecEnabled,
                            onChanged: (v) {
                              settings.update((s) => s.turboSpecEnabled = v);
                              _markReloadNeeded();
                            },
                            title: const Text(
                              'Fastel Turbo (lossless sürət rejimi)',
                            ),
                            subtitle: const Text(
                              'Kiçik köməkçi model (Qwen3-0.6B) növbəti sözləri əvvəlcədən '
                              'təxmin edir, əsas model isə onları öz dəqiq hesabı ilə '
                              'yoxlayır — cavab keyfiyyəti dəyişmir. Yalnız eyni söz ehtiyatına '
                              '(tokenizer) malik Qwen3 ailəsi modellərində aktivləşir. '
                              'Draft faylı: models/drafts/Qwen3-0.6B-Q4_K_M.gguf.',
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: settings.showExperimental,
                            onChanged: (v) =>
                                settings.update((s) => s.showExperimental = v),
                            title: const Text(
                              'Experimental (CPU) modelləri göstər',
                            ),
                            subtitle: const Text(
                              'Experimental (CPU) arxitekturalı (məs. bailingmoe3) '
                              'modelləri söhbət seçicisində və Modellərdə göstər.',
                            ),
                          ),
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
                            Expanded(
                              child: Text(
                                'Yaradıcılıq (temperature)',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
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
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Təkrar cəzası (repeat penalty)',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              settings.repeatPenalty.toStringAsFixed(2),
                              style: FastelText.mono.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                        Slider(
                          value: settings.repeatPenalty.clamp(1.0, 1.5),
                          min: 1.0,
                          max: 1.5,
                          divisions: 10,
                          label: settings.repeatPenalty.toStringAsFixed(2),
                          onChanged: (v) =>
                              settings.update((s) => s.repeatPenalty = v),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Maksimum cavab tokeni (0 = kontekst sonuna qədər)',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _OptionChips<int>(
                          options: const [
                            (0, 'Avtomatik', Icons.all_inclusive_rounded),
                            (512, '512', Icons.text_fields_rounded),
                            (1024, '1024', Icons.text_fields_rounded),
                            (2048, '2048', Icons.text_fields_rounded),
                          ],
                          selected: settings.maxTokens,
                          onSelected: (v) =>
                              settings.update((s) => s.maxTokens = v),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Spekulativ sürət (ngram draft, 0 = söndür)',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _OptionChips<int>(
                          options: const [
                            (0, 'Söndür', Icons.bolt_outlined),
                            (4, '4 (standart)', Icons.bolt_rounded),
                            (8, '8 (kod üçün)', Icons.speed_rounded),
                          ],
                          selected: settings.specNgram,
                          onSelected: (v) {
                            settings.update((s) => s.specNgram = v);
                            _markReloadNeeded();
                          },
                        ),
                        if (_reloadNeeded && loadedModel != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: FastelPalette.surfaceHigh,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: FastelPalette.accent.withValues(
                                  alpha: 0.45,
                                ),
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
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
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
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 17,
                                  ),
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
                    title: 'Fastel Server (mühərrik · Engine A)',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tətbiq Fastel Server mühərrikini (tandem-server.exe, Engine A) '
                          'özü işə salır və 127.0.0.1:11435 ünvanında OpenAI-uyğun API kimi '
                          'istifadə edir. Model seçəndə server avtomatik olaraq həmin modelə '
                          'keçir; əl ilə start_fastel.bat işlətmək lazım deyil. Port 11435 '
                          'aşağıdaki yerli API serveri ilə ortaqdır — ikisi eyni vaxtda '
                          'işləməməlidir.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: settings.fastelServerAuto,
                            onChanged: (v) =>
                                settings.update((s) => s.fastelServerAuto = v),
                            title: const Text(
                              'Açılışda Fastel Server avtomatik başlasın',
                            ),
                            subtitle: Text(
                              'Hazırkı model: ${settings.fastelServerModel}',
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          state.serverLoading
                              ? 'Yüklənir… (${state.serverModelKey})'
                              : state.server.isRunning
                              ? 'İşləyir: ${state.server.currentKey}'
                                    '${state.server.startedByUs ? '' : ' · xarici server'}'
                                    ' · ${state.server.baseUrl}'
                              : 'Dayanıb — model seçəndə avtomatik başlayacaq.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: state.server.isRunning
                                ? FastelPalette.success
                                : FastelPalette.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (state.serverError != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Xəta: ${state.serverError}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: FastelPalette.danger,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: state.serverLoading
                                  ? null
                                  : () async {
                                      final ok = await state.restartServer();
                                      if (!context.mounted) return;
                                      showAppToast(
                                        context,
                                        ok
                                            ? 'Fastel Server hazırdır: ${state.server.currentKey}'
                                            : 'Fastel Server başlamadı: ${state.serverError ?? ''}',
                                        icon: ok
                                            ? Icons.check_circle_rounded
                                            : Icons.error_outline_rounded,
                                      );
                                    },
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text('Yenidən başlat'),
                            ),
                            OutlinedButton.icon(
                              onPressed:
                                  state.serverLoading || !state.server.isRunning
                                  ? null
                                  : () => state.stopServer(),
                              icon: const Icon(Icons.stop_rounded, size: 17),
                              label: const Text('Dayandır'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Section(
                    title: 'Yerli API serveri (OpenAI-uyğun)',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tətbiq yüklü lokal FastelCore modelini 127.0.0.1:11435 ünvanında '
                          'OpenAI-uyğun API kimi xarici proqramlara (curl, Python, LM Studio '
                          'və s.) açır. Ollama-nın 11434 portuna heç vaxt toxunmur. Qeyd: '
                          'Fastel Server də 11435 istifadə edir — eyni vaxtda yalnız biri '
                          'aktiv ola bilər.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: settings.apiServerEnabled,
                            onChanged: (v) async {
                              await state.setApiServerEnabled(v);
                              if (!context.mounted) return;
                              if (v && state.apiServerError != null) {
                                showAppToast(
                                  context,
                                  'API server açılmadı: ${state.apiServerError}',
                                  icon: Icons.error_outline_rounded,
                                );
                              } else if (v) {
                                showAppToast(
                                  context,
                                  'API server açıldı: ${state.apiServer.baseUrl}',
                                  icon: Icons.hub_rounded,
                                );
                              }
                            },
                            title: const Text('Yerli API serveri aktiv olsun'),
                            subtitle: Text(
                              state.apiServer.isRunning
                                  ? 'Aktivdir: ${state.apiServer.baseUrl}'
                                  : 'Söndürülüb — yandırıldıqda http://127.0.0.1:11435/v1',
                            ),
                          ),
                        ),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: settings.apiServerLan,
                            onChanged: (v) async {
                              settings.update((s) => s.apiServerLan = v);
                              await state.refreshApiServer();
                            },
                            title: const Text(
                              'Şəbəkəyə aç (0.0.0.0 — Open WebUI Docker / başqa cihaz)',
                            ),
                            subtitle: const Text(
                              'Söndürüləndə yalnız bu kompüter (127.0.0.1) qoşula bilər. '
                              'Open WebUI Docker-də və ya başqa cihazda işləyirsə yandırın.',
                            ),
                          ),
                        ),
                        if (state.apiServer.isRunning) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: context.fill,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: FastelPalette.stroke),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: SelectableText(
                                        state.apiServer.baseUrl,
                                        style: FastelText.mono.copyWith(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Linki kopyala',
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(
                                            text: state.apiServer.baseUrl,
                                          ),
                                        );
                                        if (context.mounted) {
                                          showAppToast(
                                            context,
                                            'API linki kopyalandı',
                                          );
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 17,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'curl nümunəsi:',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: FastelPalette.muted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SelectableText(
                                  'curl ${state.apiServer.baseUrl}/chat/completions '
                                  '-H "Content-Type: application/json" '
                                  '-d \'{"messages":[{"role":"user","content":"Salam"}]}\'',
                                  style: FastelText.mono.copyWith(fontSize: 11),
                                ),
                                if (state.apiServerLanUrls.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Şəbəkə ünvanları (Open WebUI / başqa cihaz):',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: FastelPalette.muted,
                                    ),
                                  ),
                                  for (final u in state.apiServerLanUrls)
                                    SelectableText(
                                      u,
                                      style: FastelText.mono.copyWith(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                ],
                                const SizedBox(height: 6),
                                Text(
                                  'Open WebUI: Connections → OpenAI API → Base URL: '
                                  '${state.apiServer.baseUrl} · API Key: fastel (istənilən). '
                                  'Ollama bağlantısı üçün: http://127.0.0.1:${state.apiServer.port ?? 11435}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: FastelPalette.muted,
                                    height: 1.4,
                                  ),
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
                    title: 'Səviyyə, seriya və nailiyyətlər',
                    child: Builder(
                      builder: (context) {
                        final level = Engagement.levelForXp(settings.xp);
                        final into = Engagement.xpIntoLevel(settings.xp);
                        final unlocked = settings.achievements.toSet();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '🔥 ${settings.streakDays} günlük seriya · '
                                    '⭐ Səviyyə $level — ${Engagement.levelTitle(level)}',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${settings.xp} XP',
                                  style: FastelText.mono.copyWith(fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: into / 100.0,
                                minHeight: 6,
                                backgroundColor: context.fill,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final id in Engagement.orderedBadges)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: unlocked.contains(id)
                                          ? FastelPalette.primary.withValues(
                                              alpha: 0.12,
                                            )
                                          : context.fill,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: unlocked.contains(id)
                                            ? FastelPalette.primary
                                            : FastelPalette.stroke,
                                      ),
                                    ),
                                    child: Text(
                                      '${Engagement.badgeIcon(id)} ${Engagement.badgeTitle(id)}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: unlocked.contains(id)
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: unlocked.contains(id)
                                            ? FastelPalette.text
                                            : FastelPalette.muted,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Bütün irəliləyiş yalnız bu cihazda saxlanılır. '
                              'Hər mesaj +5 XP, günün ilk mesajı +5 əlavə XP və '
                              'yeni nailiyyət +20 XP qazandırır.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: FastelPalette.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        );
                      },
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
                              icon: const Icon(
                                Icons.folder_open_rounded,
                                size: 17,
                              ),
                              label: const Text('Qovluğu aç'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () {
                                state.benchmarks.clear();
                                showAppToast(
                                  context,
                                  'Benchmark tarixçəsi təmizləndi',
                                );
                              },
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 17,
                              ),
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
                            color: context.fill,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: context.line),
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
                                    contentPadding: EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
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
                              showAppToast(
                                context,
                                'Hugging Face token yadda saxlanıldı',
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
                      'rejimini açıb-söndürmək olar. Alətlər həm kompüterdə, həm mobil telefonda işləyir: '
                      'hesablayıcı, vahid çevirici, tarix/saat, hava proqnozu, veb səhifə oxuma, '
                      'qeydlər və tapşırıqlar (Alətlər bölməsi ilə ortaq), sistem məlumatı, '
                      'fayl axtarışı/oxuma və sandbox-a fayl yazma. Kompüterdə əlavə olaraq '
                      'run_python (20 saniyə limit) və MCP stdio serverləri də dəstəklənir. '
                      'Alətlər → MCP bölməsindən xarici MCP serverləri qoşmaq olar.',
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
                          'tətbiqi. Mühərrik: FastelCore (llama.cpp əsaslı C++/CUDA, '
                          'MoE ekspert axını ilə). Model xətti: Qwen3-30B-A3B, '
                          'GLM-4.7-Flash, Qwen3-Next-80B-A3B, gpt-oss-120b, '
                          'Gemma 4 E2B-it, Qwen2.5-7B (və gələcəkdə DeepSeek V4.1 Flash). '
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
                              style: TextStyle(
                                fontSize: 12,
                                color: FastelPalette.muted,
                              ),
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
                          'Gemma 4: Gemma Terms of Use · digər modellər öz lisenziyaları ilə',
                          style: TextStyle(
                            fontSize: 11,
                            color: FastelPalette.muted,
                          ),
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
        color: context.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.line),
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
                ? context.fg.withValues(alpha: 0.1)
                : context.fill,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelected(option.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: option.$1 == selected
                        ? context.fg.withValues(alpha: 0.45)
                        : context.line,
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
