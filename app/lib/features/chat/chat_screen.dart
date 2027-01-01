import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/model_store.dart';
import '../../core/chat/chat_controller.dart';
import '../../core/chat/follow_ups.dart';
import '../../core/chat/thinking_split.dart';
import '../../core/engagement.dart';
import '../../core/conversations.dart';
import '../../core/device_advisor.dart';
import '../../core/platform/app_paths.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';
import '../widgets/app_toast.dart';
import '../widgets/fastel_logo.dart';
import '../widgets/markdown_text.dart';
import '../widgets/stream_dots.dart';
import '../widgets/thinking_card.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.embedded = false});

  /// When true (WindowsShell), the shell's custom title bar provides the
  /// model/status header and this screen only renders chat + composer.
  final bool embedded;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  int _lastTurns = 0;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(AppState state, [String? preset]) {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty || state.chat.isGenerating || state.serverLoading) return;
    if (!state.chat.isLoaded) {
      _pickModel(context, state);
      return;
    }
    _controller.clear();
    unawaited(state.chat.send(text, agentMode: state.agentMode));
    _scrollToBottom(force: true);
  }

  void _scrollToBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (force || (max - _scroll.offset) < 260) {
        _scroll.animateTo(
          max,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickModel(BuildContext context, AppState state) async {
    if (Theme.of(context).platform == TargetPlatform.windows) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Theme.of(ctx).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: ctx.line),
          ),
          child: SizedBox(width: 560, child: _ModelSheet(state: state)),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => _ModelSheet(state: state),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final chat = state.chat;

    if (chat.turns.length != _lastTurns) {
      _lastTurns = chat.turns.length;
      _scrollToBottom(force: true);
    } else if (chat.isGenerating) {
      _scrollToBottom();
    }

    var lastAssistantIdx = -1;
    for (var i = chat.turns.length - 1; i >= 0; i--) {
      if (!chat.turns[i].isUser) {
        lastAssistantIdx = i;
        break;
      }
    }

    return Scaffold(
      backgroundColor: context.bg,
      appBar: widget.embedded
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(58),
              child: _TopBar(
                state: state,
                onPickModel: () => _pickModel(context, state),
              ),
            ),
      body: Column(
        children: [
          if (chat.error != null)
            _ErrorBanner(message: chat.error!, onClose: chat.clearError),
          if (state.serverError != null)
            _ErrorBanner(
              message: 'Fastel Server: ${state.serverError}',
              onClose: state.clearServerError,
            ),
          if (state.serverLoading || (!widget.embedded && chat.isLoading))
            const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: chat.turns.isEmpty
                ? _EmptyChat(
                    state: state,
                    onPickModel: () => _pickModel(context, state),
                    onSend: (text) => _send(state, text),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                    itemCount: chat.turns.length,
                    itemBuilder: (context, index) => Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 740),
                        child: _TurnBubble(
                          turn: chat.turns[index],
                          index: index,
                          isLastAssistant: index == lastAssistantIdx,
                        ),
                      ),
                    ),
                  ),
          ),
          if (chat.isLoaded) _metricsBar(context, chat),
          _composer(context, state, chat),
        ],
      ),
    );
  }

  Widget _metricsBar(BuildContext context, ChatController chat) {
    final state = AppScope.of(context);
    final info = chat.info;
    ChatTurn? lastAssistant;
    for (final t in chat.turns.reversed) {
      if (!t.isUser && t.text.isNotEmpty) {
        lastAssistant = t;
        break;
      }
    }
    final tps = lastAssistant?.tokensPerSecond;
    final ttft = lastAssistant?.secondsToFirstToken;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                _Metric(
                  icon: Icons.speed_rounded,
                  text: tps == null
                      ? '— tok/s (decode)'
                      : '${tps.toStringAsFixed(1)} tok/s (decode)',
                ),
                _Metric(
                  icon: Icons.timer_outlined,
                  text: ttft == null
                      ? '— TTFT'
                      : 'TTFT ${ttft < 1 ? '${(ttft * 1000).round()} ms' : '${ttft.toStringAsFixed(2)} s'}',
                ),
                _Metric(
                  icon: Icons.data_object_rounded,
                  text: info == null
                      ? '— kontekst'
                      : formatContext(info.contextLength),
                ),
                if (info != null && info.isMoE)
                  const _Metric(icon: Icons.bolt_rounded, text: 'MoE'),
                if (state.agentMode &&
                    AppScope.read(context).mcp.servers
                        .any((s) => s.status == 'ready'))
                  _Metric(
                    icon: Icons.auto_awesome_rounded,
                    text:
                        '${AppScope.read(context).mcp.servers.where((s) => s.status == 'ready').fold<int>(0, (a, b) => a + b.tools.length)} MCP aləti',
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _composer(BuildContext context, AppState state, ChatController chat) {
    final loaded = chat.isLoaded;
    final serverBusy = state.serverLoading;
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: context.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.line),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          enabled: loaded && !chat.isGenerating && !serverBusy,
                          minLines: 1,
                          maxLines: 6,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(state),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontSize: 13.5, height: 1.45),
                          decoration: InputDecoration(
                            hintText: serverBusy
                                ? 'Fastel Server yüklənir… (${state.serverModelKey})'
                                : loaded
                                ? (state.agentMode
                                      ? 'Agentə tapşırıq yazın...'
                                      : 'Mesaj yazın...')
                                : 'Əvvəlcə model seçin',
                            hintStyle: TextStyle(
                              color: context.sub,
                              fontSize: 13,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: chat.isGenerating ? 'Dayandır' : 'Göndər',
                        child: Material(
                          color: chat.isGenerating
                              ? FastelPalette.danger
                              : loaded && !serverBusy
                              ? context.fg
                              : context.fill,
                          borderRadius: BorderRadius.circular(9),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: chat.isGenerating
                                ? chat.stop
                                : serverBusy
                                ? null
                                : loaded
                                ? () => _send(state)
                                : () => _pickModel(context, state),
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                chat.isGenerating
                                    ? Icons.stop_rounded
                                    : loaded
                                    ? Icons.arrow_upward_rounded
                                    : Icons.memory_rounded,
                                size: 18,
                                color: chat.isGenerating
                                    ? Colors.white
                                    : loaded
                                    ? context.bg
                                    : context.sub,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  state.agentMode
                      ? 'Agent aktiv · fayl, qeyd, tapşırıq, hava və hesablama alətləri bu cihazda işləyir'
                      : 'Fastel LLM cihazınızda işləyir · mesajlar internetə göndərilmir',
                  style: TextStyle(fontSize: 10.5, color: context.sub),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.state, required this.onPickModel});

  final AppState state;
  final VoidCallback onPickModel;

  @override
  Widget build(BuildContext context) {
    final chat = state.chat;
    final theme = Theme.of(context);
    final loaded = chat.isLoaded;
    final remote = chat.remoteEndpoint;
    return Container(
      decoration: BoxDecoration(
        color: context.bg,
        border: Border(bottom: BorderSide(color: context.line)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onPickModel,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FastelLogo(size: 22),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              loaded
                                  ? state.activeModelLabel
                                  : (state.serverLoading
                                        ? 'Fastel Server yüklənir…'
                                        : 'Fastel LLM'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: chat.isLoading || state.serverLoading
                                        ? FastelPalette.accent
                                        : loaded
                                        ? FastelPalette.success
                                        : context.sub,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    state.serverLoading
                                        ? 'Fastel Server yüklənir… (${state.serverModelKey})'
                                        : chat.isLoading
                                        ? 'Model yüklənir...'
                                        : loaded
                                        ? (remote != null
                                              ? (remote.id == 'fastel-server'
                                                    ? 'Fastel Server · ${remote.model.isNotEmpty ? remote.model : state.serverModelKey}'
                                                    : 'API · ${remote.displayLabel}')
                                              : 'Offline · bu cihazda')
                                        : 'Model seçilməyib',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: context.sub,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.unfold_more_rounded,
                        size: 14,
                        color: context.sub,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Agent rejimi: fayllar, qeydlər, tapşırıqlar, hava, hesablama və MCP alətləri',
            child: Semantics(
              button: true,
              selected: state.agentMode,
              label: 'Agent rejimi',
              child: Material(
                color: state.agentMode
                    ? context.fg.withValues(alpha: 0.1)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: state.toggleAgentMode,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: state.agentMode ? context.sub : context.line,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          state.agentMode
                              ? Icons.check_circle_rounded
                              : Icons.auto_awesome_rounded,
                          size: 14,
                          color: state.agentMode
                              ? context.accentInk
                              : context.sub,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Agent',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: state.agentMode
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: state.agentMode ? context.fg : context.sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Söhbət tarixçəsi',
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            visualDensity: VisualDensity.compact,
            onPressed: () => _showHistorySheet(context, state),
            icon: const Icon(Icons.history_rounded, size: 19),
          ),
          IconButton(
            tooltip: 'Yeni söhbət',
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            visualDensity: VisualDensity.compact,
            onPressed: state.startNewChat,
            icon: const Icon(Icons.add_comment_outlined, size: 19),
          ),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({
    required this.state,
    required this.onPickModel,
    required this.onSend,
  });

  final AppState state;
  final VoidCallback onPickModel;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final chat = state.chat;
    final theme = Theme.of(context);
    final device = state.device;
    final rec = DeviceAdvisor.recommended(device);
    final loaded = chat.isLoaded;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              const FastelLogo(size: 40),
              const SizedBox(height: 14),
              Text(
                loaded
                    ? 'Sizə necə kömək edə bilərəm?'
                    : 'Fastel LLM-ə xoş gəlmisiniz',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                loaded
                    ? 'Sual verin, mətn və kod yazdırın — hər şey cihazınızda, internet olmadan işləyir.'
                    : 'Başlamaq üçün cihazınıza uyğun modeli seçin. Model bir dəfə yüklənir, sonra internet lazım olmur.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.sub,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              if (chat.isLoading || state.serverLoading)
                _InfoCard(
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          state.serverLoading
                              ? 'Fastel Server yüklənir… (${state.serverModelKey}). '
                                    'Mühərrik modeli GPU/RAM-a yükləyir — ilk açılış '
                                    '10–30 saniyə çəkə bilər.'
                              : 'Model yüklənir... İlk yüklənmə 30–60 saniyə çəkə bilər.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.sub,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (!loaded)
                _InfoCard(
                  accent: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 210),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TÖVSİYƏ OLUNAN MODEL',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    letterSpacing: 0.8,
                                    fontWeight: FontWeight.w700,
                                    color: context.sub,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  rec.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: context.fill,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: context.line),
                            ),
                            child: Text(
                              DeviceAdvisor.verdictLabel(device, rec),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${DeviceAdvisor.deviceSummary(device)}. ${DeviceAdvisor.recommendationReason(device, rec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.sub,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: onPickModel,
                            icon: const Icon(Icons.memory_rounded, size: 16),
                            label: const Text('Model seç'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => state.selectTab(1),
                            icon: const Icon(Icons.memory_rounded, size: 16),
                            label: const Text('Bütün modellər'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.panel,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, size: 14, color: context.sub),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          chat.model != null
                              ? '${chat.model!.displayName} · '
                                    '${formatBytes(chat.info?.fileBytes ?? chat.model!.bytes)} · '
                                    '${chat.info?.isMoE == true ? 'MoE' : 'sıx model'}'
                                    '${state.agentMode ? ' · Agent aktiv' : ''}'
                              : '${state.activeModelLabel}'
                                    '${chat.remoteEndpoint != null && chat.remoteEndpoint!.model.isNotEmpty ? ' · ${chat.remoteEndpoint!.model}' : ''}'
                                    ' · Fastel Server (Engine A)'
                                    '${state.agentMode ? ' · Agent aktiv' : ''}',
                          style: TextStyle(fontSize: 11.5, color: context.sub),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (loaded) ...[
                  _HeroExtras(state: state),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (state.agentMode) ...[
                      _SuggestionChip(
                        icon: Icons.wb_sunny_outlined,
                        label: 'Bakıda hava necədir?',
                        onTap: () => onSend(
                          'Bakıda bu gün hava necədir? Hava alətindən istifadə et.',
                        ),
                      ),
                      _SuggestionChip(
                        icon: Icons.task_alt_rounded,
                        label: 'Tapşırıqlarımı göstər',
                        onTap: () => onSend('Tapşırıqlarımı göstər.'),
                      ),
                      _SuggestionChip(
                        icon: Icons.computer_rounded,
                        label: 'Sistem məlumatı',
                        onTap: () => onSend('Sistem məlumatını göstər.'),
                      ),
                      _SuggestionChip(
                        icon: Icons.folder_outlined,
                        label: 'Faylları siyahıla',
                        onTap: () => onSend('Ev qovluğumdakı faylları göstər.'),
                      ),
                    ] else ...[
                      _SuggestionChip(
                        icon: Icons.code_rounded,
                        label: 'Kod nümunəsi',
                        onTap: () => onSend(
                          'Python-da verilmiş siyahıdakı cüt ədədləri seçib yeni siyahı qaytaran qısa funksiya yaz.',
                        ),
                      ),
                      _SuggestionChip(
                        icon: Icons.language_rounded,
                        label: 'HTML qiymət kartı',
                        onTap: () => onSend(
                          'Müasir qiymət kartları (3 plan) olan tam HTML sənədi yaz.',
                        ),
                      ),
                      _SuggestionChip(
                        icon: Icons.calculate_outlined,
                        label: 'Riyazi izah',
                        onTap: () =>
                            onSend('17 × 23 neçədir? Addımlarla izah et.'),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroExtras extends StatelessWidget {
  const _HeroExtras({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final settings = state.settings;
    final theme = Theme.of(context);
    final level = Engagement.levelForXp(settings.xp);
    final into = Engagement.xpIntoLevel(settings.xp);
    final presetNames = <String>[
      AppSettings.defaultPersonaName,
      AppSettings.codeMentorPersonaName,
      AppSettings.mathTeacherPersonaName,
      AppSettings.creativeWriterPersonaName,
    ].where((n) => settings.personaPrompts.containsKey(n)).toList();
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final name in presetNames)
              _PersonaChip(
                label: name == AppSettings.defaultPersonaName
                    ? 'Fastel (dost)'
                    : name,
                selected: settings.activePersona == name,
                onTap: () {
                  if (!settings.systemPromptEnabled) {
                    settings.update((s) {
                      s.activePersona = name;
                      s.systemPromptEnabled = true;
                    });
                  } else {
                    settings.update((s) => s.activePersona = name);
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '🔥 ${settings.streakDays} gün · ⭐ Sv. $level ${Engagement.levelTitle(level)} · 🏅 ${settings.achievements.length}/${Engagement.orderedBadges.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.sub,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 68,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: into / 100.0,
                  minHeight: 4,
                  backgroundColor: context.fill,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PersonaChip extends StatelessWidget {
  const _PersonaChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? FastelPalette.primary.withValues(alpha: 0.14)
          : context.fill,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? FastelPalette.primary : FastelPalette.stroke,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? FastelPalette.text : FastelPalette.muted,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showHistorySheet(BuildContext context, AppState state) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) => const _HistorySheet(),
  );
}

class _HistorySheet extends StatefulWidget {
  const _HistorySheet();

  @override
  State<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<_HistorySheet> {
  String _query = '';

  Future<void> _rename(Conversation c) async {
    final ctrl = TextEditingController(text: c.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Söhbətin adı'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ləğv et'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Saxla'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await AppScope.read(context).chat.conversations.rename(c.id, ctrl.text);
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final all = state.chat.conversations.conversations;
    final filtered = _query.trim().isEmpty
        ? all
        : all
              .where(
                (c) => c.title.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.76,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Söhbət tarixçəsi',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    state.startNewChat();
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Yeni'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Tarixçədə axtar...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
            ),
          ),
          Flexible(
            child: filtered.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(22),
                    child: Text(
                      'Söhbət tapılmadı.',
                      style: TextStyle(color: context.sub, fontSize: 12.5),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final c = filtered[i];
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        leading: Icon(
                          c.pinned
                              ? Icons.push_pin_rounded
                              : Icons.chat_bubble_outline_rounded,
                          size: 17,
                          color: c.pinned ? context.accentInk : context.sub,
                        ),
                        title: Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${c.modelName} · ${c.turns.length} mesaj',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: context.sub),
                        ),
                        trailing: PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: context.sub,
                          ),
                          onSelected: (v) async {
                            final store = state.chat.conversations;
                            if (v == 'pin') await store.togglePin(c.id);
                            if (v == 'rename') await _rename(c);
                            if (v == 'export') {
                              await AppPaths.shareText(
                                c.toMarkdown(),
                                subject: c.title,
                              );
                            }
                            if (v == 'delete') {
                              await state.chat.deleteConversation(c.id);
                            }
                          },
                          itemBuilder: (ctx) => [
                            PopupMenuItem(
                              value: 'pin',
                              child: Text(
                                c.pinned ? 'Pin-i çıxar' : 'Sabitlə (pin)',
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'rename',
                              child: Text('Adını dəyiş'),
                            ),
                            const PopupMenuItem(
                              value: 'export',
                              child: Text('Paylaş / Markdown ixrac'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Sil',
                                style: TextStyle(color: FastelPalette.danger),
                              ),
                            ),
                          ],
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          state.openConversation(c);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.panel,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: context.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: context.sub),
              const SizedBox(width: 7),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.child, this.accent = false});

  final Widget child;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent ? context.sub.withValues(alpha: 0.5) : context.line,
        ),
      ),
      child: child,
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: context.sub),
        const SizedBox(width: 4),
        Text(
          text,
          style: FastelText.mono.copyWith(fontSize: 10.5, color: context.sub),
        ),
      ],
    );
  }
}

class _TurnBubble extends StatelessWidget {
  const _TurnBubble({
    required this.turn,
    required this.index,
    required this.isLastAssistant,
  });

  final ChatTurn turn;
  final int index;
  final bool isLastAssistant;

  String _questionBefore(BuildContext context, int index) {
    final turns = AppScope.read(context).chat.turns;
    for (var i = index - 1; i >= 0; i--) {
      if (turns[i].isUser) return turns[i].text;
    }
    return '';
  }

  Future<void> _editUser(BuildContext context) async {
    final state = AppScope.read(context);
    final ctrl = TextEditingController(text: turn.text);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mesajı dəyiş və yenidən göndər'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: ctrl,
            maxLines: 6,
            minLines: 2,
            autofocus: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ləğv et'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Göndər'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await state.chat.editUserTurn(
        index,
        ctrl.text,
        agentMode: state.agentMode,
      );
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    final theme = Theme.of(context);

    if (turn.isUser) {
      final maxWidth = math.min(560.0, MediaQuery.sizeOf(context).width * 0.8);
      return Padding(
        padding: const EdgeInsets.only(bottom: 14, left: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onLongPress: () => _editUser(context),
                child: Container(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: context.isDark
                        ? const Color(0xFF2B2B2B)
                        : const Color(0xFFECECEA),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.line),
                  ),
                  child: Text(
                    turn.text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
            if (!turn.streaming)
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TinyAction(
                      icon: Icons.content_copy_rounded,
                      tooltip: 'Kopyala',
                      onTap: () => _copyText(context, turn.text),
                    ),
                    _TinyAction(
                      icon: state.isRemembered(turn.text)
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_add_outlined,
                      tooltip: state.isRemembered(turn.text)
                          ? 'Yaddaşda saxlanılıb'
                          : 'Yadda saxla — AI bunu bütün söhbətlərdə xatırlasın',
                      onTap: () {
                        if (state.isRemembered(turn.text)) {
                          showAppToast(context, 'Artıq yaddaşdadır');
                        } else {
                          state.addMemory(turn.text);
                          showAppToast(
                            context,
                            'Yaddaşa əlavə olundu — AI bunu xatırlayacaq',
                          );
                        }
                      },
                    ),
                    _TinyAction(
                      icon: Icons.edit_outlined,
                      tooltip: 'Düzənlə',
                      onTap: () => _editUser(context),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    final tps = turn.tokensPerSecond;
    final ttft = turn.secondsToFirstToken;
    final parts = splitThinking(turn.text);

    return Padding(
      padding: const EdgeInsets.only(bottom: 18, right: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: FastelLogo(size: 22),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (turn.toolTrace.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ToolTraceList(records: turn.toolTrace),
                  ),
                if (parts.thinking.isNotEmpty)
                  ThinkingCard(
                    thinking: parts.thinking,
                    active: turn.streaming && parts.thinkingOpen,
                  ),
                if (parts.answer.isEmpty &&
                    turn.streaming &&
                    !parts.thinkingOpen)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: StreamDots(size: 4.5),
                  )
                else if (parts.answer.isNotEmpty)
                  MarkdownText(
                    text: parts.answer,
                    baseStyle: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      height: 1.58,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                if (turn.streaming &&
                    parts.answer.isNotEmpty &&
                    !parts.thinkingOpen)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: StreamDots(size: 4.5),
                  ),
                if (!turn.streaming && turn.text.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 2,
                    children: [
                      _TinyAction(
                        icon: Icons.content_copy_rounded,
                        tooltip: 'Kopyala',
                        onTap: () => _copyText(
                          context,
                          parts.answer.isNotEmpty ? parts.answer : turn.text,
                        ),
                      ),
                      _TinyAction(
                        icon: Icons.ios_share_rounded,
                        tooltip: 'Paylaş / ixrac',
                        onTap: () => AppPaths.shareText(
                          parts.answer.isNotEmpty ? parts.answer : turn.text,
                          subject: 'Fastel LLM cavabı',
                        ),
                      ),
                      if (isLastAssistant)
                        _TinyAction(
                          icon: Icons.refresh_rounded,
                          tooltip: 'Cavabı yenidən yarat',
                          onTap: () => unawaited(
                            state.chat.regenerateLast(
                              agentMode: state.agentMode,
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      if (tps != null && tps > 0)
                        Text(
                          '${tps.toStringAsFixed(1)} tok/s',
                          style: FastelText.mono.copyWith(
                            fontSize: 10,
                            color: context.sub,
                          ),
                        ),
                      if (tps != null && tps > 0 && ttft != null)
                        Text(
                          '  ·  ',
                          style: TextStyle(color: context.sub, fontSize: 10),
                        ),
                      if (ttft != null)
                        Text(
                          'TTFT ${ttft.toStringAsFixed(2)} s',
                          style: FastelText.mono.copyWith(
                            fontSize: 10,
                            color: context.sub,
                          ),
                        ),
                    ],
                  ),
                  if (isLastAssistant && !state.agentMode)
                    _FollowUps(
                      question: _questionBefore(context, index),
                      answer: parts.answer.isNotEmpty
                          ? parts.answer
                          : turn.text,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FollowUps extends StatelessWidget {
  const _FollowUps({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    if (state.chat.isGenerating) return const SizedBox.shrink();
    final items = buildFollowUps(question: question, answer: answer);
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final f in items)
            _FollowUpChip(
              label: f.label,
              onTap: () {
                if (state.chat.isGenerating) return;
                unawaited(
                  state.chat.send(f.prompt, agentMode: state.agentMode),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _FollowUpChip extends StatelessWidget {
  const _FollowUpChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: context.fill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: context.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded, size: 11, color: context.sub),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: context.fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _copyText(BuildContext context, String text) {
  Clipboard.setData(ClipboardData(text: text));
  showAppToast(context, 'Kopyalandı');
}

class _TinyAction extends StatelessWidget {
  const _TinyAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 14, color: context.sub),
        ),
      ),
    );
  }
}

class _ToolTraceList extends StatefulWidget {
  const _ToolTraceList({required this.records});
  final List<ToolTraceRecord> records;

  @override
  State<_ToolTraceList> createState() => _ToolTraceListState();
}

class _ToolTraceListState extends State<_ToolTraceList> {
  final Set<int> _open = {};

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < widget.records.length; i++) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              color: context.panel,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: context.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() {
                    if (!_open.add(i)) _open.remove(i);
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          widget.records[i].ok
                              ? Icons.check_circle_outline_rounded
                              : Icons.error_outline_rounded,
                          size: 14,
                          color: widget.records[i].ok
                              ? FastelPalette.success
                              : FastelPalette.danger,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            widget.records[i].tool,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FastelText.mono.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${widget.records[i].durationMs} ms',
                          style: TextStyle(fontSize: 10, color: context.sub),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          _open.contains(i)
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 15,
                          color: context.sub,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_open.contains(i))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.records[i].argsJson != '{}')
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              widget.records[i].argsJson,
                              style: FastelText.mono.copyWith(
                                fontSize: 10.5,
                                color: context.accentInk,
                              ),
                            ),
                          ),
                        Text(
                          widget.records[i].output,
                          style: FastelText.mono.copyWith(
                            fontSize: 11,
                            height: 1.4,
                            color: context.sub,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: FastelPalette.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: FastelPalette.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 15,
            color: FastelPalette.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: FastelPalette.danger),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            iconSize: 14,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

class _ModelSheet extends StatelessWidget {
  const _ModelSheet({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final models = [
      for (final m in state.store.models)
        if (state.settings.showExperimental ||
            !ModelStore.isExperimentalModel(m))
          m,
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 10, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Model seçin',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    state.selectTab(1);
                  },
                  child: const Text('Bütün modellər'),
                ),
              ],
            ),
          ),
          Flexible(
            child: models.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(22),
                    child: Text(
                      'Hələ model yoxdur. Modellər bölməsindən yükləyin.',
                      style: TextStyle(color: context.sub, fontSize: 12.5),
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                    children: [
                      for (final m in models)
                        _ModelOption(
                          model: m,
                          selected: state.isModelActive(m),
                          onTap: () {
                            Navigator.pop(context);
                            state.openModel(m);
                          },
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ModelOption extends StatelessWidget {
  const _ModelOption({
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final InstalledModel model;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? context.fill : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? context.sub : context.line),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: context.fill,
                  child: Text(
                    model.displayName.isEmpty
                        ? '?'
                        : model.displayName[0].toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${ModelStore.roleTag(model) ?? model.quant} · ${formatBytes(model.bytes)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: ModelStore.roleTag(model) != null
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: ModelStore.isExperimentalModel(model)
                              ? FastelPalette.accent
                              : context.sub,
                        ),
                      ),
                      if (ModelStore.roleDescription(model) != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          ModelStore.roleDescription(model)!,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: context.sub,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: FastelPalette.success,
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: context.sub,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
