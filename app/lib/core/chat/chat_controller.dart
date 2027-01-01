import 'dart:async';
import 'dart:convert';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../agent_tools.dart';
import '../api/remote_api.dart';
import '../catalog/model_store.dart';
import '../conversations.dart';
import '../settings/app_settings.dart';
import 'thinking_split.dart';

class ChatTurn {
  ChatTurn({
    required this.role,
    required this.text,
    this.streaming = false,
    List<ToolTraceRecord>? toolTrace,
  }) : toolTrace = toolTrace ?? [];

  final String role; // 'user' | 'assistant'
  String text;
  bool streaming;
  int tokenPieces = 0;
  double? secondsToFirstToken;
  double? tokensPerSecond;
  final List<ToolTraceRecord> toolTrace;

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
  RemoteEndpoint? _remote;
  EngineConfig _config = const EngineConfig();
  SamplingParams _sampling = const SamplingParams();
  String _systemPrompt = '';
  bool _thinkingEnabled = true;

  /// Called once per user message (wired by AppState for engagement/XP).
  void Function()? onUserMessage;

  final List<ChatTurn> turns = [];
  String? _currentConversationId;
  bool _generating = false;
  bool _stopRequested = false;
  bool _loading = false;
  String? _error;
  StreamSubscription<String>? _subscription;
  DateTime? _startedAt;
  DateTime? _firstTokenAt;
  int _lastNotifyMs = 0;

  FastelEngine? get engine => _engine;
  InstalledModel? get model => _model;
  RemoteEndpoint? get remoteEndpoint => _remote;
  bool get isRemote => _remote != null;
  bool get isLoaded => _engine != null || _remote != null;
  bool get isGenerating => _generating;
  bool get isLoading => _loading;
  String? get error => _error;
  ModelInfo? get info => _engine?.info;
  String? get currentConversationId => _currentConversationId;

  void configure({
    required EngineConfig config,
    required SamplingParams sampling,
    String systemPrompt = '',
    bool thinkingEnabled = true,
  }) {
    _config = config;
    _sampling = sampling;
    _systemPrompt = systemPrompt.trim();
    _thinkingEnabled = thinkingEnabled;
  }

  Future<void> load(InstalledModel model, {bool keepTurns = false}) async {
    if (_loading) return;
    if (_generating) stop();
    _loading = true;
    _error = null;
    notifyListeners();

    final previous = _engine;
    _engine = null;
    _remote = null;
    _model = null;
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

  /// Connects to an OpenAI-compatible API endpoint (localhost llama.cpp /
  /// LM Studio or a remote server link) instead of a local GGUF file.
  Future<void> connectRemote(
    RemoteEndpoint endpoint, {
    bool keepTurns = false,
  }) async {
    if (_loading) return;
    if (_generating) stop();
    _loading = true;
    _error = null;
    notifyListeners();
    final previous = _engine;
    _engine = null;
    _model = null;
    try {
      if (previous != null) await previous.dispose();
      _remote = endpoint;
      if (!keepTurns) {
        turns.clear();
        _currentConversationId = null;
      }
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
    _remote = null;
    notifyListeners();
    await engine?.dispose();
  }

  Future<void> send(String text, {bool agentMode = false}) async {
    final engine = _engine;
    if ((engine == null && _remote == null) || _generating) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    turns.add(ChatTurn(role: 'user', text: trimmed));
    onUserMessage?.call();
    final assistant = ChatTurn(role: 'assistant', text: '', streaming: true);
    turns.add(assistant);
    _generating = true;
    _stopRequested = false;
    _error = null;
    _startedAt = DateTime.now();
    _firstTokenAt = null;
    notifyListeners();

    final history = buildHistory(
      turns: turns,
      excludeTurn: assistant,
      systemPrompt: _effectiveSystemPrompt(),
      agentMode: agentMode,
      arch: info?.arch ?? '',
      thinkingEnabled: _thinkingEnabled,
    );

    if (engine == null && _remote != null) {
      await _runRemote(history, assistant);
      return;
    }
    if (engine == null) return;

    if (agentMode) {
      final handled = await _tryDirectAgentCommand(
        trimmed,
        assistant,
        _startedAt!,
      );
      if (!handled) {
        await _runAgentLoop(engine, history, assistant, _startedAt!);
      }
      return;
    }

    try {
      _subscription = engine
          .chat(history, sampling: _sampling)
          .listen(
            (piece) {
              assistant.text += piece;
              assistant.tokenPieces++;
              final now = DateTime.now();
              if (_firstTokenAt == null) {
                _firstTokenAt = now;
                assistant.secondsToFirstToken =
                    now.difference(_startedAt!).inMilliseconds / 1000;
              }
              final decodeMs = now.difference(_firstTokenAt!).inMilliseconds;
              if (decodeMs > 0 && assistant.tokenPieces > 1) {
                assistant.tokensPerSecond =
                    (assistant.tokenPieces - 1) * 1000 / decodeMs;
              }
              _notifyThrottled();
            },
            onError: (Object e) {
              _error = e is FastelException ? e.message : e.toString();
              assistant.text = _clean(assistant.text, agentMode);
              assistant.streaming = false;
              // A failed turn with no text would leave an empty bubble behind.
              if (assistant.text.isEmpty) turns.remove(assistant);
              _generating = false;
              _persistConversation();
              notifyListeners();
            },
            onDone: () {
              final cleaned = _clean(assistant.text, agentMode);
              if (!_stopRequested && _isNoAnswer(cleaned)) {
                // The fine-tune sometimes collapses to the literal "No_answer."
                // token. Retry once with a corrective nudge instead of showing
                // that dead end to the user.
                assistant.text = cleaned;
                notifyListeners();
                unawaited(_retryAfterNoAnswer(history, assistant));
                return;
              }
              assistant.text = cleaned;
              _finishTurn(assistant);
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

  Future<void> _runRemote(
    List<ChatMessage> history,
    ChatTurn assistant,
  ) async {
    final ep = _remote;
    if (ep == null) {
      _finishTurn(assistant);
      return;
    }
    try {
      final stream = RemoteApi.streamChat(
        baseUrl: ep.baseUrl,
        apiKey: ep.apiKey,
        model: ep.model,
        messages: [
          for (final m in history) {'role': m.role, 'content': m.content},
        ],
        temperature: _sampling.temperature,
        maxTokens: _sampling.maxTokens,
      );
      await for (final piece in stream) {
        if (_stopRequested) break;
        assistant.text += piece;
        assistant.tokenPieces++;
        final now = DateTime.now();
        if (_firstTokenAt == null) {
          _firstTokenAt = now;
          assistant.secondsToFirstToken =
              now.difference(_startedAt!).inMilliseconds / 1000;
        }
        final decodeMs = now.difference(_firstTokenAt!).inMilliseconds;
        if (decodeMs > 0 && assistant.tokenPieces > 1) {
          assistant.tokensPerSecond =
              (assistant.tokenPieces - 1) * 1000 / decodeMs;
        }
        _notifyThrottled();
      }
      assistant.text = _clean(assistant.text);
    } catch (e) {
      _error = e.toString();
      assistant.text = _clean(assistant.text);
      if (assistant.text.isEmpty) turns.remove(assistant);
    }
    _finishTurn(assistant);
  }

  /// The old narrow fine-tunes (Fastel-4B app/think) were removed from the
  /// lineup, so no installed file is excluded from the app-knowledge block.
  /// Kept as an empty set so a future narrow fine-tune can be added back in
  /// one place.
  static const Set<String> _ownNarrowModels = <String>{};

  /// Every general model in the lineup (Qwen3-30B-A3B, GLM-4.7-Flash,
  /// Qwen3-Next-80B-A3B, gpt-oss-120b, Gemma 4 E2B-it, Qwen2.5-7B) gets a
  /// verified compact Fastel app knowledge block appended to its persona so
  /// it can answer questions about our project accurately. Only our own
  /// narrow fine-tunes (none in the current lineup) would be excluded.
  static bool needsAppKnowledge(String fileName) =>
      fileName.isNotEmpty && !_ownNarrowModels.contains(fileName);

  String _effectiveSystemPrompt() {
    final base = _systemPrompt.trim();
    if (base.isEmpty) return '';
    final file = _model?.fileName ?? '';
    if (_engine == null || !needsAppKnowledge(file)) {
      return base;
    }
    return '$base\n\n${AppSettings.fastelKnowledgePrompt}';
  }

  /// One-shot stream used by the built-in local OpenAI-compatible API server.
  /// Runs on the currently loaded local engine without touching the chat turns.
  Stream<String> apiStream(
    List<ChatMessage> msgs, {
    double? temperature,
    int? maxTokens,
  }) async* {
    final engine = _engine;
    if (engine == null || _remote != null) {
      throw StateError('No local model loaded');
    }
    if (_generating) {
      throw StateError('Model is busy generating another reply');
    }
    _generating = true;
    _stopRequested = false;
    notifyListeners();
    try {
      final history = [for (final m in msgs) m];
      final sp = _sampling.copyWith(
        temperature: temperature ?? _sampling.temperature,
        maxTokens: maxTokens ?? _sampling.maxTokens,
      );
      await for (final piece in engine.chat(history, sampling: sp)) {
        if (_stopRequested) break;
        yield piece;
      }
    } finally {
      _generating = false;
      notifyListeners();
    }
  }

  /// One automatic retry when the model answers with the literal `No_answer.`
  /// token (a known artefact of the SFT data). The corrective turn is only
  /// used for this generation and never persisted into the conversation.
  Future<void> _retryAfterNoAnswer(
    List<ChatMessage> history,
    ChatTurn assistant,
  ) async {
    final engine = _engine;
    if (engine == null || _stopRequested) {
      _finishTurn(assistant);
      return;
    }
    final retryHistory = <ChatMessage>[
      ...history,
      const ChatMessage('assistant', 'No_answer.'),
      const ChatMessage(
        'user',
        'Bu cavab uyğun deyil. İndi suala Azərbaycan dilində qısa və aydın cavab ver.',
      ),
    ];
    final retrySampling = _sampling.copyWith(
      temperature: (_sampling.temperature + 0.15).clamp(0.0, 1.5).toDouble(),
    );
    assistant.text = '';
    assistant.streaming = true;
    assistant.tokenPieces = 0;
    assistant.secondsToFirstToken = null;
    _firstTokenAt = null;
    _error = null;
    notifyListeners();
    try {
      _subscription = engine.chat(retryHistory, sampling: retrySampling).listen(
        (piece) {
          assistant.text += piece;
          assistant.tokenPieces++;
          final now = DateTime.now();
          if (_firstTokenAt == null) {
            _firstTokenAt = now;
            assistant.secondsToFirstToken =
                now.difference(_startedAt!).inMilliseconds / 1000;
          }
          final decodeMs = now.difference(_firstTokenAt!).inMilliseconds;
          if (decodeMs > 0 && assistant.tokenPieces > 1) {
            assistant.tokensPerSecond =
                (assistant.tokenPieces - 1) * 1000 / decodeMs;
          }
          _notifyThrottled();
        },
        onError: (Object e) {
          _error = e is FastelException ? e.message : e.toString();
          assistant.text = 'Bu suala dəqiq cavab tapa bilmədim.';
          _finishTurn(assistant);
        },
        onDone: () {
          final cleaned = _clean(assistant.text);
          if (_stopRequested) {
            assistant.text = cleaned.isEmpty
                ? 'Bu suala dəqiq cavab tapa bilmədim.'
                : cleaned;
          } else if (cleaned.isEmpty || _isNoAnswer(cleaned)) {
            assistant.text =
                'Bu suala dəqiq cavab tapa bilmədim. Sualı bir az fərqli yazsan, yenidən cəhd edə bilərəm.';
          } else {
            assistant.text = cleaned;
          }
          _finishTurn(assistant);
        },
        cancelOnError: true,
      );
    } catch (e) {
      _error = e is FastelException ? e.message : e.toString();
      assistant.text = 'Bu suala dəqiq cavab tapa bilmədim.';
      _finishTurn(assistant);
    }
  }

  void _finishTurn(ChatTurn assistant) {
    assistant.streaming = false;
    _generating = false;
    _stopRequested = false;
    _subscription = null;
    _persistConversation();
    notifyListeners();
  }

  static bool _isNoAnswer(String text) {
    final t = text
        .toLowerCase()
        .replaceAll(RegExp(r'[\s.!?,;:_-]+'), ' ')
        .trim();
    return t == 'no answer' || t == 'noanswer';
  }

  /// Deterministic shortcuts for common local-agent requests. Small/weak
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
    } else if (lower.contains('tapşırıqları göstər') ||
        lower.contains('tapşırıq siyahısı') ||
        lower.contains('list tasks')) {
      title = 'Tapşırıqlar';
      result = await AgentTools.execute('task_list', {});
    } else if (lower.contains('qeydləri göstər') ||
        lower.contains('qeyd siyahısı')) {
      title = 'Qeydlər';
      result = await AgentTools.execute('note_list', {});
    }
    if (result == null) return false;
    final elapsed = DateTime.now().difference(started).inMilliseconds;
    assistant.toolTrace.add(
      ToolTraceRecord(
        tool: title ?? 'alət',
        argsJson: '{}',
        ok: result.ok,
        output: result.output,
        durationMs: elapsed,
      ),
    );
    assistant.text = result.ok
        ? '**$title**\n\n${result.output}'
        : '**$title**\n\nXəta: ${result.output}';
    assistant.streaming = false;
    assistant.secondsToFirstToken = elapsed / 1000;
    assistant.tokensPerSecond = null;
    _generating = false;
    _stopRequested = false;
    _persistConversation();
    notifyListeners();
    return true;
  }

  /// Runs a bounded tool-use loop: up to 6 model steps / 8 tool calls per turn,
  /// supporting both Qwen `<tool_call>` blocks and plain JSON tool calls.
  Future<void> _runAgentLoop(
    FastelEngine engine,
    List<ChatMessage> history,
    ChatTurn assistant,
    DateTime started,
  ) async {
    final working = List<ChatMessage>.from(history);
    final sampling = _sampling.copyWith(
      temperature: _sampling.temperature > 0.3 ? 0.25 : _sampling.temperature,
    );
    var totalPieces = 0;
    var decodeMsTotal = 0;
    var toolCalls = 0;
    const maxSteps = 6;
    const maxToolCalls = 8;
    String currentToolStatus = '';
    try {
      for (var step = 0; step < maxSteps; step++) {
        if (_stopRequested) break;
        final buf = StringBuffer();
        var stepPieces = 0;
        DateTime? stepFirst;
        DateTime? stepLast;
        final stream = engine.chat(working, sampling: sampling);
        await for (final piece in stream) {
          if (_stopRequested) {
            engine.cancel();
            break;
          }
          final now = DateTime.now();
          stepFirst ??= now;
          stepLast = now;
          buf.write(piece);
          totalPieces++;
          stepPieces++;
          if (stepPieces == 1) {
            assistant.secondsToFirstToken ??=
                now.difference(started).inMilliseconds / 1000;
          }
          // Only live-stream non-JSON prose so tool JSON never flashes raw.
          final partial = buf.toString();
          final trimmed = partial.trimLeft();
          if (!trimmed.startsWith('{') &&
              !trimmed.startsWith('```') &&
              !trimmed.startsWith('<tool_call>')) {
            assistant.text = trimmed;
            _notifyThrottled();
          }
        }
        if (stepFirst != null && stepLast != null) {
          decodeMsTotal += stepLast.difference(stepFirst).inMilliseconds;
        }
        final full = buf.toString();
        assistant.tokenPieces = totalPieces;
        final call = AgentTools.extractToolCall(stripThinking(full));
        if (call == null || _stopRequested) {
          assistant.text = _clean(full, true);
          break;
        }
        if (toolCalls >= maxToolCalls || step == maxSteps - 1) {
          final finalSampling = sampling.copyWith(temperature: 0.3);
          working.add(ChatMessage('assistant', full));
          working.add(
            const ChatMessage(
              'user',
              'Alət limitinə çatıldı. Yeni alət ÇAĞIRMA — yuxarıdakı məlumatlarla istifadəçiyə qısa və tam son cavab ver.',
            ),
          );
          final finalBuf = StringBuffer();
          await for (final piece in engine.chat(
            working,
            sampling: finalSampling,
          )) {
            if (_stopRequested) {
              engine.cancel();
              break;
            }
            finalBuf.write(piece);
            totalPieces++;
            assistant.text = finalBuf.toString();
            _notifyThrottled();
          }
          assistant.text = _clean(finalBuf.toString(), true);
          break;
        }

        final tool = call['tool'] as String;
        final args = <String, dynamic>{};
        final rawArgs = call['args'];
        if (rawArgs is Map) {
          rawArgs.forEach((k, v) => args[k.toString()] = v);
        }
        toolCalls++;
        currentToolStatus = tool;
        assistant.text = '**Alət işlədilir:** `$tool`...';
        notifyListeners();

        final toolStart = DateTime.now();
        final result = await AgentTools.execute(tool, args);
        final toolMs = DateTime.now().difference(toolStart).inMilliseconds;
        assistant.toolTrace.add(
          ToolTraceRecord(
            tool: tool,
            argsJson: jsonEncode(args),
            ok: result.ok,
            output: result.output,
            durationMs: toolMs,
          ),
        );
        notifyListeners();

        working.add(ChatMessage('assistant', full));
        working.add(
          ChatMessage(
            'user',
            'Tool result ($tool)${result.ok ? '' : ' [error]'}:\n${result.output}\n\n'
                'Continue. If you need another tool, reply with one JSON object in {"tool":"name","args":{...}} format; '
                'otherwise answer the user in Azerbaijani (or their language) without any tool JSON.',
          ),
        );
      }
    } catch (e) {
      if (_stopRequested) {
        assistant.text = _clean(assistant.text, true);
      } else {
        _error = e is FastelException ? e.message : e.toString();
        if (assistant.text.isEmpty) turns.remove(assistant);
      }
    } finally {
      if (currentToolStatus.isNotEmpty &&
          assistant.text.contains('Alət işlədilir')) {
        assistant.text = '';
      }
      assistant.text = _clean(assistant.text, true);
      if (assistant.text.isEmpty &&
          assistant.toolTrace.isNotEmpty &&
          !_stopRequested) {
        assistant.text = 'Alətlər icra olundu (yuxarıdakı nəticələrə baxın).';
      }
      assistant.streaming = false;
      if (decodeMsTotal > 0 && totalPieces > 1) {
        assistant.tokensPerSecond = (totalPieces - 1) * 1000 / decodeMsTotal;
      }
      _generating = false;
      _stopRequested = false;
      _persistConversation();
      notifyListeners();
    }
  }

  /// Regenerates the last assistant reply from the preceding user message.
  Future<void> regenerateLast({bool agentMode = false}) async {
    if (_generating) return;
    var lastUserIdx = -1;
    for (var i = turns.length - 1; i >= 0; i--) {
      if (turns[i].isUser) {
        lastUserIdx = i;
        break;
      }
    }
    if (lastUserIdx < 0) return;
    final prompt = turns[lastUserIdx].text;
    turns.removeRange(lastUserIdx, turns.length);
    unawaited(_engine?.reset());
    notifyListeners();
    await send(prompt, agentMode: agentMode);
  }

  /// Replaces a user turn's text and re-runs the conversation from there.
  Future<void> editUserTurn(
    int index,
    String newText, {
    bool agentMode = false,
  }) async {
    if (_generating || index < 0 || index >= turns.length) return;
    if (!turns[index].isUser) return;
    final trimmed = newText.trim();
    if (trimmed.isEmpty) return;
    turns.removeRange(index, turns.length);
    unawaited(_engine?.reset());
    notifyListeners();
    await send(trimmed, agentMode: agentMode);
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
      t.text = _clean(t.text, t.toolTrace.isNotEmpty);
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
      ..addAll(
        conversation.turns.map(
          (t) => ChatTurn(
            role: t.role,
            text: t.text,
            toolTrace: List.of(t.toolTrace),
          ),
        ),
      );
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
    return collapsed.length > 46 ? '${collapsed.substring(0, 45)}…' : collapsed;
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
        .map(
          (t) => StoredTurn(
            role: t.role,
            text: t.text,
            toolTrace: List.of(t.toolTrace),
          ),
        )
        .toList(growable: false);
    final conv = Conversation(
      id: id,
      title: title,
      modelName:
          _model?.displayName ??
          _remote?.displayLabel ??
          existing?.modelName ??
          'Model',
      modelFileName:
          _model?.fileName ??
          (_remote != null
              ? remoteConversationFileName(_remote!)
              : existing?.modelFileName ?? ''),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      turns: stored,
      pinned: existing?.pinned ?? false,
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

  /// Format rules appended to the system message (never into user text).

  /// Assembles engine messages with persona/format rules in a real `system`
  /// role at index 0. Keeping the system prompt at the start of the sequence
  /// preserves KV-cache prefix reuse (`reuse_cache` in fastel.cpp) across turns
  /// and agent steps. Templates without native system support (e.g. Gemma)
  /// merge the leading system message inside `llama_chat_apply_template`.
  static const gemmaThinkingTrigger =
      "Let's think carefully first. Once you're done thinking, you will "
      'proceed directly to your final answer, with no explanation or '
      'reference to the thinking process.';

  /// Qwen3-Instruct templates have no thinking kwarg; a short step-by-step
  /// directive in the system message gives the same effect without changing
  /// the rendered prompt shape beyond one sentence.
  static const qwenThinkingTrigger =
      'Cavabdan əvvəl qısa addımlarla düşün: problemi hissələrə ayır, '
      'aralıq hesablamaları göstər və yalnız sonda qısa yekun cavab yaz.';

  static List<ChatMessage> buildHistory({
    required Iterable<ChatTurn> turns,
    ChatTurn? excludeTurn,
    String systemPrompt = '',
    bool agentMode = false,
    String arch = '',
    bool thinkingEnabled = true,
  }) {
    final history = <ChatMessage>[
      for (final t in turns)
        if (t != excludeTurn)
          if ((t.isUser ? t.text : stripThinking(t.text)).trim().isNotEmpty)
            ChatMessage(
              t.role,
              (t.isUser ? t.text : stripThinking(t.text)).trim(),
            ),
    ];
    final lowArch = arch.toLowerCase();
    // Gemma 3n's thinking is prompt-driven (system sentence); Qwen models
    // (Qwen3-30B-A3B, Qwen3-Next-80B-A3B, Qwen2.5-7B) get the AZ
    // step-by-step nudge via the system message. The old Qwen3-8B
    // `/no_think` suffix is gone together with that model; no user turn is
    // modified any more, which also keeps KV-prefix reuse stable.
    final think = thinkingEnabled
        ? (lowArch == 'gemma3n'
            ? gemmaThinkingTrigger
            : (lowArch.startsWith('qwen') ? qwenThinkingTrigger : ''))
        : '';
    // Note: no table/chart format guide here any more — A/B tests showed it
    // made small models wrap even one-line answers into broken Markdown tables
    // and confused Gemma's chat template.
    final sys = [
      systemPrompt.trim(),
      think,
      if (agentMode) AgentTools.systemInstructions.trim(),
    ].where((s) => s.isNotEmpty).join('\n\n');
    if (sys.isNotEmpty) {
      history.insert(0, ChatMessage('system', sys));
    }
    return history;
  }

  static final RegExp _specialTokens = RegExp(
    r'</?(?:start_of_turn|end_of_turn|stop_of_turn|bos|eos|pad|unk|image_soft_token)>'
    r'|<\|(?:im_start|im_end|endoftext|eot_id|start_header_id|end_header_id|role_end|role_start)\|>',
    caseSensitive: false,
  );

  static String _clean(String text, [bool agentMode = false]) {
    final stripped = text.replaceAll(_specialTokens, '');
    return agentMode ? AgentTools.stripToolBlocks(stripped) : stripped.trim();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _engine?.dispose();
    super.dispose();
  }
}
