import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/model_store.dart';
import '../../core/chat/chat_controller.dart';
import '../../core/device_advisor.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';
import '../widgets/fastel_logo.dart';
import '../widgets/stream_dots.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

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
    if (text.isEmpty || state.chat.isGenerating) return;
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
    final theme = Theme.of(context);

    if (chat.turns.length != _lastTurns) {
      _lastTurns = chat.turns.length;
      _scrollToBottom(force: true);
    } else if (chat.isGenerating) {
      _scrollToBottom();
    }

    return Scaffold(
      backgroundColor: FastelPalette.voidBg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(46),
        child: _TopBar(
          state: state,
          onPickModel: () => _pickModel(context, state),
        ),
      ),
      body: Column(
        children: [
          if (chat.error != null)
            _ErrorBanner(message: chat.error!, onClose: chat.clearError),
          if (chat.isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: chat.turns.isEmpty
                ? _EmptyChat(
                    state: state,
                    onPickModel: () => _pickModel(context, state),
                    onSend: (text) => _send(state, text),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                    itemCount: chat.turns.length,
                    itemBuilder: (context, index) => Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: _TurnBubble(turn: chat.turns[index]),
                      ),
                    ),
                  ),
          ),
          if (chat.isLoaded) _metricsBar(context, chat, theme),
          _composer(context, state, chat, theme),
        ],
      ),
    );
  }

  Widget _metricsBar(BuildContext context, ChatController chat, ThemeData theme) {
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
        constraints: const BoxConstraints(maxWidth: 720),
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
                  text: tps == null ? '— tok/s' : '${tps.toStringAsFixed(1)} tok/s',
                ),
                _Metric(
                  icon: Icons.timer_outlined,
                  text: ttft == null ? '— ilk token' : '${ttft.toStringAsFixed(2)} s',
                ),
                _Metric(
                  icon: Icons.data_object_rounded,
                  text: info == null
                      ? '— kontekst'
                      : formatContext(info.contextLength),
                ),
                if (info != null && info.isMoE)
                  const _Metric(icon: Icons.bolt_rounded, text: 'MoE'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _composer(
    BuildContext context,
    AppState state,
    ChatController chat,
    ThemeData theme,
  ) {
    final loaded = chat.isLoaded;
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: FastelPalette.surfaceHigh,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: FastelPalette.stroke),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          enabled: loaded && !chat.isGenerating,
                          minLines: 1,
                          maxLines: 6,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(state),
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontSize: 13.5, height: 1.45),
                          decoration: InputDecoration(
                            hintText: loaded
                                ? 'Mesaj yazın...'
                                : 'Əvvəlcə model seçin',
                            hintStyle: const TextStyle(
                              color: FastelPalette.muted,
                              fontSize: 13,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: chat.isGenerating ? 'Dayandır' : 'Göndər',
                        child: Material(
                          color: chat.isGenerating
                              ? FastelPalette.danger
                              : loaded
                                  ? FastelPalette.primary
                                  : FastelPalette.surface,
                          borderRadius: BorderRadius.circular(7),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(7),
                            onTap: chat.isGenerating
                                ? chat.stop
                                : loaded
                                    ? () => _send(state)
                                    : () => _pickModel(context, state),
                            child: SizedBox(
                              width: 30,
                              height: 30,
                              child: Icon(
                                chat.isGenerating
                                    ? Icons.stop_rounded
                                    : loaded
                                        ? Icons.arrow_upward_rounded
                                        : Icons.memory_rounded,
                                size: 17,
                                color: chat.isGenerating
                                    ? Colors.white
                                    : loaded
                                        ? const Color(0xFF141414)
                                        : FastelPalette.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Fastel LLM offline işləyir · cavablar cihazınızda yaradılır',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: FastelPalette.muted,
                  ),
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
    return Container(
      decoration: const BoxDecoration(
        color: FastelPalette.voidBg,
        border: Border(bottom: BorderSide(color: Color(0xFF2C2C2C))),
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onPickModel,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FastelLogo(size: 22),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            loaded ? chat.model!.displayName : 'Fastel LLM',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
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
                                  color: chat.isLoading
                                      ? FastelPalette.accent
                                      : loaded
                                          ? FastelPalette.success
                                          : FastelPalette.muted,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                chat.isLoading
                                    ? 'Model yüklənir...'
                                    : loaded
                                        ? 'Offline · bu cihazda'
                                        : 'Model seçilməyib',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: FastelPalette.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.unfold_more_rounded,
                        size: 14,
                        color: FastelPalette.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Lokal agent rejimi: sistem, fayl və Python alətləri',
            child: Semantics(
              button: true,
              selected: state.agentMode,
              label: 'Agent rejimi',
              child: Material(
                color: state.agentMode
                    ? FastelPalette.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: state.toggleAgentMode,
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: state.agentMode
                            ? const Color(0xFF676767)
                            : FastelPalette.stroke,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          state.agentMode
                              ? Icons.check_circle_rounded
                              : Icons.auto_awesome_rounded,
                          size: 13,
                          color: state.agentMode
                              ? FastelPalette.text
                              : FastelPalette.muted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Agent',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight:
                                state.agentMode ? FontWeight.w700 : FontWeight.w500,
                            color: state.agentMode
                                ? FastelPalette.text
                                : FastelPalette.muted,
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
            onPressed: () => _showHistorySheet(context, state),
            icon: const Icon(Icons.history_rounded, size: 18),
          ),
          IconButton(
            tooltip: 'Yeni söhbət',
            onPressed: state.startNewChat,
            icon: const Icon(Icons.add_comment_outlined, size: 18),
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
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              const FastelLogo(size: 36),
              const SizedBox(height: 14),
              Text(
                loaded ? 'Sizə necə kömək edə bilərəm?' : 'Fastel LLM-ə xoş gəlmisiniz',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                loaded
                    ? 'Sual verin, mətn yazdırın və ya kod yazdırın — hər şey bu cihazda işləyir.'
                    : 'Başlamaq üçün cihazınıza uyğun modeli seçin. Model bir dəfə yüklənir, sonra internet lazım olmur.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: FastelPalette.muted,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              if (chat.isLoading)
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
                          'Model yüklənir... İlk yüklənmə 30–60 saniyə çəkə bilər.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (!loaded) ...[
                _InfoCard(
                  accent: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TÖVSİYƏ OLUNAN MODEL',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    letterSpacing: 0.8,
                                    fontWeight: FontWeight.w700,
                                    color: FastelPalette.muted,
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
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: FastelPalette.surfaceHigh,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: FastelPalette.stroke),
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
                        '${DeviceAdvisor.deviceSummary(device)}. '
                        '${DeviceAdvisor.recommendationReason(device, rec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: FastelPalette.muted,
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
                ),
              ] else ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: FastelPalette.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: FastelPalette.stroke),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.bolt_rounded,
                          size: 14, color: FastelPalette.muted),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${chat.model!.displayName} · '
                          '${formatBytes(chat.info?.fileBytes ?? chat.model!.bytes)} · '
                          '${chat.info?.isMoE == true ? 'MoE' : 'sıx model'}'
                          '${state.agentMode ? ' · Agent aktiv' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: FastelPalette.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.agentMode) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Agent rejimi aktivdir: “Sistem məlumatını göstər” və ya '
                    '“Ev qovluğumdakı faylları göstər” yaza bilərsiniz.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: FastelPalette.muted,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (state.agentMode) ...[
                      _SuggestionChip(
                        icon: Icons.computer_rounded,
                        label: 'Sistem məlumatını göstər',
                        onTap: () => onSend('Sistem məlumatını göstər.'),
                      ),
                      _SuggestionChip(
                        icon: Icons.folder_outlined,
                        label: 'Qovluğu göstər',
                        onTap: () => onSend('Ev qovluğumdakı faylları göstər.'),
                      ),
                    ] else ...[
                      _SuggestionChip(
                        icon: Icons.code_rounded,
                        label: 'Siyahıdakı cüt ədədləri seç',
                        onTap: () => onSend(
                            'Python-da verilmiş siyahıdakı 2-yə bölünən (cüt) ədədləri seçib yeni siyahı qaytaran qısa funksiya yaz.'),
                      ),
                      _SuggestionChip(
                        icon: Icons.notes_rounded,
                        label: 'Mətni qısaca izah et',
                        onTap: () => onSend(
                            'Offline süni intellektin üstünlüklərini 3 bənddə qısaca izah et.'),
                      ),
                      _SuggestionChip(
                        icon: Icons.calculate_outlined,
                        label: '17 × 23 neçədir?',
                        onTap: () => onSend('17 × 23 neçədir? Addımlarla izah et.'),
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

Future<void> _showHistorySheet(BuildContext context, AppState state) async {
  final conversations = state.chat.conversations.conversations;
  final theme = Theme.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: theme.colorScheme.surface,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Söhbət tarixçəsi',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    state.startNewChat();
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Yeni söhbət'),
                ),
              ],
            ),
          ),
          Flexible(
            child: conversations.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(22),
                    child: Text(
                      'Hələ söhbət tarixçəsi yoxdur.',
                      style: TextStyle(color: FastelPalette.muted, fontSize: 12.5),
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                    children: [
                      for (final c in conversations)
                        ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7),
                          ),
                          title: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            c.modelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: FastelPalette.muted,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: FastelPalette.muted,
                          ),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            state.openConversation(c);
                          },
                        ),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );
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
      color: FastelPalette.surface,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: FastelPalette.stroke),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: FastelPalette.muted),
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
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent ? const Color(0xFF4A4A4A) : FastelPalette.stroke,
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
        Icon(icon, size: 12, color: FastelPalette.muted),
        const SizedBox(width: 4),
        Text(
          text,
          style: FastelText.mono.copyWith(
            fontSize: 10.5,
            color: FastelPalette.muted,
          ),
        ),
      ],
    );
  }
}

class _TurnBubble extends StatelessWidget {
  const _TurnBubble({required this.turn});

  final ChatTurn turn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (turn.isUser) {
      final maxWidth = math.min(540.0, MediaQuery.sizeOf(context).width * 0.78);
      return Padding(
        padding: const EdgeInsets.only(bottom: 14, left: 40),
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: FastelPalette.surfaceHigh,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: FastelPalette.stroke),
            ),
            child: SelectableText(
              turn.text,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13.5, height: 1.45),
            ),
          ),
        ),
      );
    }

    final tps = turn.tokensPerSecond;
    final ttft = turn.secondsToFirstToken;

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
                if (turn.text.isEmpty && turn.streaming)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: StreamDots(size: 4.5),
                  )
                else
                  SelectableText(
                    turn.text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      height: 1.58,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                if (turn.streaming && turn.text.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: StreamDots(size: 4.5),
                  ),
                if (!turn.streaming && turn.text.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        if (tps != null && tps > 0)
                          Text(
                            '${tps.toStringAsFixed(1)} tok/s',
                            style: FastelText.mono.copyWith(
                              fontSize: 10,
                              color: FastelPalette.muted,
                            ),
                          ),
                        if (tps != null && tps > 0 && ttft != null)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text('·',
                                style: TextStyle(color: FastelPalette.muted)),
                          ),
                        if (ttft != null)
                          Text(
                            '${ttft.toStringAsFixed(2)} s',
                            style: FastelText.mono.copyWith(
                              fontSize: 10,
                              color: FastelPalette.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
          const Icon(Icons.error_outline_rounded,
              size: 15, color: FastelPalette.danger),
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
    final models = state.store.models;
    final current = state.chat.model;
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
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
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
                ? const Padding(
                    padding: EdgeInsets.all(22),
                    child: Text(
                      'Hələ model yoxdur. Modellər bölməsindən yükləyin.',
                      style: TextStyle(color: FastelPalette.muted, fontSize: 12.5),
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                    children: [
                      for (final m in models)
                        _ModelOption(
                          model: m,
                          selected: current?.fileName == m.fileName,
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
        color: selected ? FastelPalette.surfaceHigh : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? const Color(0xFF4C4C4C)
                    : FastelPalette.stroke,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: FastelPalette.surfaceHigh,
                  child: Text(
                    model.displayName.isEmpty
                        ? '?'
                        : model.displayName[0].toUpperCase(),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 11),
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
                        '${model.quant} · ${formatBytes(model.bytes)}'
                        '${model.architecture.isNotEmpty ? ' · ${model.architecture}' : ''}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: FastelPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(Icons.check_circle_rounded,
                      size: 16, color: FastelPalette.success)
                else
                  const Icon(Icons.chevron_right_rounded,
                      size: 17, color: FastelPalette.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
