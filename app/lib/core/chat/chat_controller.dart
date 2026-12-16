import 'dart:async';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../agent_tools.dart';
import '../catalog/model_store.dart';
import '../conversations.dart';

class ChatTurn {
  ChatTurn({required this.role, required this.text, this.streaming = false});

  final String role; // 'user' | 'assistant'
  String text;
  bool streaming;
  int tokenPieces = 0;
  double? secondsToFirstToken;
  double? tokensPerSecond;

  bool get isUser => role == 'user';
}

/// Owns the loaded model and the conversation.
///
/// One engine at a time: switching models unloads the previous one first, which
/// is exactly what phone memory requires.
class ChatController extends ChangeNotifier {
  ChatController({required this.store, required this.conversations});

  final ModelStore store;
  final ConversationStore conversations;

  FastelEngine? _engine;
  InstalledModel? _model;
  EngineConfig _config = const EngineConfig();
  SamplingParams _sampling = const SamplingParams();
  String _systemPrompt = '';

  final List<ChatTurn> turns = [];
  String? _currentConversationId;
  bool _generating = false;
  bool _stopRequested = false;
  bool _loading = false;
  String? _error;
  StreamSubscription<String>? _subscription;
  DateTime? _startedAt;
  int _lastNotifyMs = 0;

  FastelEngine? get engine => _engine;
  InstalledModel? get model => _model;
  bool get isLoaded => _engine != null;
  bool get isGenerating => _generating;
  bool get isLoading => _loading;
  String? get error => _error;
  ModelInfo? get info => _engine?.info;
  String? get currentConversationId => _currentConversationId;

  void configure({
    required EngineConfig config,
    required SamplingParams sampling,
    String systemPrompt = '',
  }) {
    _config = config;
    _sampling = sampling;
    _systemPrompt = systemPrompt.trim();
  }

  Future<void> load(InstalledModel model, {bool keepTurns = false}) async {
    if (_loading) return;
    if (_generating) stop();
    _loading = true;
    _error = null;
    notifyListeners();

    final previous = _engine;
    _engine = null;
    try {
      if (previous != null) {
        await previous.dispose();
      }
      final engine = await FastelEngine.open(model.file.path, config: _config);
      _engine = engine;
      _model = model;
      if (!keepTurns) {
        turns.clear();
        _currentConversationId = null;
      }
    } on FastelException catch (e) {
      _error = e.message;
      _model = null;
      if (!keepTurns) turns.clear();
    } catch (e) {
      _error = e.toString();
      _model = null;
      if (!keepTurns) turns.clear();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> unload() async {
    if (_generating) stop();
    final engine = _engine;
    _engine = null;
    _model = null;
    notifyListeners();
    await engine?.dispose();
  }

  Future<void> send(String text, {bool agentMode = false}) async {
    final engine = _engine;
    if (engine == null || _generating) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    turns.add(ChatTurn(role: 'user', text: trimmed));
    final assistant = ChatTurn(role: 'assistant', text: '', streaming: true);
    turns.add(assistant);
    _generating = true;
    _stopRequested = false;
    _error = null;
    _startedAt = DateTime.now();
    notifyListeners();

    final history = turns
        .where((t) => t.text.trim().isNotEmpty && t != assistant)
        .map((t) => ChatMessage(t.role, t.text))
        .toList();

    final effectivePrompt = agentMode
        ? '$_systemPrompt\n\n${AgentTools.systemInstructions}'
        : _systemPrompt;

    // Many chat templates (Gemma 2, older Llama) reject a dedicated system
    // role. Prefixing the first user turn keeps the persona portable across
    // every supported model family.
    if (effectivePrompt.isNotEmpty && history.isNotEmpty) {
      final firstUser = history.indexWhere((m) => m.role == 'user');
      if (firstUser >= 0) {
        history[firstUser] = ChatMessage(
          'user',
          '$effectivePrompt\n\n${history[firstUser].content}',
        );
      }
    }

    if (agentMode) {
      final handled = await _tryDirectAgentCommand(trimmed, assistant, _startedAt!);
      if (!handled) {
        await _runAgentLoop(engine, history, assistant, _startedAt!);
      }
      return;
    }

    try {
      _subscription = engine.chat(history, sampling: _sampling).listen(
        (piece) {
          assistant.text += piece;
          assistant.tokenPieces++;
          final elapsed = DateTime.now().difference(_startedAt!).inMilliseconds;
          assistant.secondsToFirstToken ??= elapsed / 1000;
          if (elapsed > 0) {
            assistant.tokensPerSecond = assistant.tokenPieces * 1000 / elapsed;
          }
          _notifyThrottled();
        },
        onError: (Object e) {
          _error = e is FastelException ? e.message : e.toString();
          assistant.text = _clean(assistant.text);
          assistant.streaming = false;
          // A failed turn with no text would leave an empty bubble behind.
          if (assistant.text.isEmpty) turns.remove(assistant);
          _generating = false;
          _persistConversation();
          notifyListeners();
        },
        onDone: () {
          assistant.text = _clean(assistant.text);
          assistant.streaming = false;
          _generating = false;
          _subscription = null;
          _persistConversation();
          notifyListeners();
        },
        cancelOnError: true,
      );
    } catch (e) {
      _error = e is FastelException ? e.message : e.toString();
      assistant.text = _clean(assistant.text);
      assistant.streaming = false;
      if (assistant.text.isEmpty) turns.remove(assistant);
      _generating = false;
      _stopRequested = false;
      _subscription = null;
      _persistConversation();
      notifyListeners();
    }
  }

  /// Deterministic shortcuts for common local-agent requests. Weak 4B/8B
  /// models do not always emit valid tool JSON, so these well-known commands
  /// run the tool directly and show its output.
  Future<bool> _tryDirectAgentCommand(
    String text,
    ChatTurn assistant,
    DateTime started,
  ) async {
    final lower = text.toLowerCase();
    AgentToolResult? result;
    String? title;
    if (lower.contains('sistem məlumat') ||
        lower.contains('system info') ||
        lower.contains('sistem haqqında')) {
      title = '🖥 Sistem məlumatı';
      result = await AgentTools.execute('system_info', {});
    } else if (lower.contains('faylları göstər') ||
        lower.contains('qovluğu göstər') ||
        lower.contains('fayl siyahısı') ||
        lower.contains('list files')) {
      title = '📁 Ev qovluğundakı fayllar';
      result = await AgentTools.execute('list_dir', {'path': ''});
    }
    if (result == null) return false;
    final elapsed = DateTime.now().difference(started).inMilliseconds;
    assistant.text = result.ok
        ? '$title\n\n${result.output}'
        : '$title\n\nXəta: ${result.output}';
    assistant.streaming = false;
    assistant.secondsToFirstToken = elapsed / 1000;
    assistant.tokensPerSecond = null;
    _generating = false;
    _stopRequested = false;
    _persistConversation();
    notifyListeners();
    return true;
  }

  /// Runs a bounded tool-use loop: the model may emit a JSON tool call up to
  /// three times; tool output is fed back and the final reply is shown.
  Future<void> _runAgentLoop(
    FastelEngine engine,
    List<ChatMessage> history,
    ChatTurn assistant,
    DateTime started,
  ) async {
    final working = List<ChatMessage>.from(history);
    final sampling = _sampling.copyWith(
      temperature: _sampling.temperature > 0.25 ? 0.2 : _sampling.temperature,
    );
    var totalPieces = 0;
    try {
      for (var step = 0; step < 4; step++) {
        if (_stopRequested) break;
        final buf = StringBuffer();
        await for (final piece in engine.chat(working, sampling: sampling)) {
          if (_stopRequested) {
            engine.cancel();
            break;
          }
          buf.write(piece);
          totalPieces++;
        }
        final full = buf.toString();
        assistant.secondsToFirstToken ??=
            DateTime.now().difference(started).inMilliseconds / 1000;
        assistant.tokenPieces = totalPieces;
        final call = AgentTools.extractToolCall(full);
        if (call == null || _stopRequested) {
          assistant.text = _clean(full);
          break;
        }
        final tool = call['tool'] as String;
        final args = <String, dynamic>{};
        final rawArgs = call['args'];
        if (rawArgs is Map) {
          rawArgs.forEach((k, v) => args[k.toString()] = v);
        }
        assistant.text = '🔧 Alət işlədilir: $tool...';
        notifyListeners();
        final result = await AgentTools.execute(tool, args);
        if (step == 3) {
          assistant.text =
              'Alət dövrü həddi aşıldı.\n\nAlətin nəticəsi:\n${result.output}';
          break;
        }
        working.add(ChatMessage('assistant', full));
        working.add(ChatMessage(
          'user',
          'Tool result ($tool)${result.ok ? '' : ' [error]'}:\n${result.output}\n\n'
              'Continue. If you need another tool, reply with one JSON object; '
              'otherwise answer the user in Azerbaijani.',
        ));
      }
    } catch (e) {
      if (_stopRequested) {
        assistant.text = _clean(assistant.text.replaceAll('🔧', '').trim());
      } else {
        _error = e is FastelException ? e.message : e.toString();
        assistant.text =
            (assistant.text.startsWith('🔧') ? '' : assistant.text).trim();
        if (assistant.text.isEmpty) turns.remove(assistant);
      }
    } finally {
      final elapsed = DateTime.now().difference(started).inMilliseconds;
      if (assistant.text.startsWith('🔧')) assistant.text = '';
      assistant.text = _clean(assistant.text);
      assistant.streaming = false;
      if (elapsed > 0 && totalPieces > 0) {
        assistant.tokensPerSecond = totalPieces * 1000 / elapsed;
      }
      _generating = false;
      _stopRequested = false;
      _persistConversation();
      notifyListeners();
    }
  }

  void stop() {
    _stopRequested = true;
    _engine?.cancel();
    final sub = _subscription;
    if (sub != null) {
      unawaited(sub.cancel());
      _subscription = null;
    }
    for (final t in turns) {
      t.streaming = false;
      t.text = _clean(t.text);
    }
    _generating = false;
    _persistConversation();
    notifyListeners();
  }

  /// Starts a fresh empty conversation; history remains in the sidebar.
  void newChat() {
    if (_generating) stop();
    turns.clear();
    _currentConversationId = null;
    _error = null;
    unawaited(_engine?.reset());
    notifyListeners();
  }

  void clear() => newChat();

  Future<void> deleteConversation(String id) async {
    await conversations.remove(id);
    if (_currentConversationId == id) {
      turns.clear();
      _currentConversationId = null;
      _error = null;
      unawaited(_engine?.reset());
    }
    notifyListeners();
  }

  Future<void> openConversation(Conversation conversation) async {
    if (_generating) stop();
    _currentConversationId = conversation.id;
    _error = null;
    turns
      ..clear()
      ..addAll(conversation.turns.map(
        (t) => ChatTurn(role: t.role, text: t.text),
      ));
    notifyListeners();
    final fileName = conversation.modelFileName;
    if (fileName.isEmpty) return;
    InstalledModel? match;
    for (final m in store.models) {
      if (m.fileName == fileName) {
        match = m;
        break;
      }
    }
    if (match != null && _model?.fileName != match.fileName) {
      await load(match, keepTurns: true);
    }
  }

  String _titleFrom(String text) {
    final collapsed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return 'Yeni söhbət';
    return collapsed.length > 46
        ? '${collapsed.substring(0, 45)}…'
        : collapsed;
  }

  void _persistConversation() {
    final visible = turns
        .where((t) => t.role == 'user' || t.text.trim().isNotEmpty)
        .toList();
    if (!visible.any((t) => t.isUser)) return;
    final now = DateTime.now();
    final existing = _currentConversationId == null
        ? null
        : conversations.byId(_currentConversationId!);
    final id = existing?.id ?? now.microsecondsSinceEpoch.toString();
    _currentConversationId = id;
    final firstUser = visible.firstWhere(
      (t) => t.isUser,
      orElse: () => visible.first,
    );
    final title = (existing != null && existing.title.isNotEmpty)
        ? existing.title
        : _titleFrom(firstUser.text);
    final stored = visible
        .map((t) => StoredTurn(role: t.role, text: t.text))
        .toList(growable: false);
    final conv = Conversation(
      id: id,
      title: title,
      modelName: _model?.displayName ?? existing?.modelName ?? 'Model',
      modelFileName: _model?.fileName ?? existing?.modelFileName ?? '',
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      turns: stored,
    );
    unawaited(conversations.upsert(conv));
  }

  Future<BenchResult?> benchmark({int tokens = 64}) async {
    final engine = _engine;
    if (engine == null) return null;
    try {
      return await engine.benchmark(tokens: tokens);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return null;
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void _notifyThrottled() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastNotifyMs < 80) return;
    _lastNotifyMs = now;
    notifyListeners();
  }

  /// Some chat templates leak control tokens into the decoded text. Strip the
  /// well-known ones so the bubble ends cleanly.
  static final RegExp _specialTokens = RegExp(
    r'</?(?:start_of_turn|end_of_turn|stop_of_turn|bos|eos|pad|unk|image_soft_token)>'
    r'|<\|(?:im_start|im_end|endoftext|eot_id|start_header_id|end_header_id|role_end|role_start)\|>',
    caseSensitive: false,
  );

  static String _clean(String text) =>
      text.replaceAll(_specialTokens, '').trim();

  @override
  void dispose() {
    _subscription?.cancel();
    _engine?.dispose();
    super.dispose();
  }
}
