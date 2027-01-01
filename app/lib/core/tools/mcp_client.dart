import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../agent_tools.dart';
import '../platform/app_paths.dart';

/// MCP server configuration persisted in `mcp_servers.json`.
class McpServerConfig {
  McpServerConfig({
    required this.id,
    required this.name,
    required this.transport, // 'stdio' | 'http'
    this.command = '',
    this.args = const [],
    this.url = '',
    this.enabled = true,
  });

  final String id;
  final String name;
  final String transport;
  final String command;
  final List<String> args;
  final String url;
  final bool enabled;

  McpServerConfig copyWith({
    String? name,
    String? transport,
    String? command,
    List<String>? args,
    String? url,
    bool? enabled,
  }) =>
      McpServerConfig(
        id: id,
        name: name ?? this.name,
        transport: transport ?? this.transport,
        command: command ?? this.command,
        args: args ?? this.args,
        url: url ?? this.url,
        enabled: enabled ?? this.enabled,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'transport': transport,
        'command': command,
        'args': args,
        'url': url,
        'enabled': enabled,
      };

  factory McpServerConfig.fromJson(Map<String, Object?> json) => McpServerConfig(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: json['name'] as String? ?? 'MCP',
        transport: json['transport'] as String? ?? 'http',
        command: json['command'] as String? ?? '',
        args: (json['args'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        url: json['url'] as String? ?? '',
        enabled: json['enabled'] as bool? ?? true,
      );
}

/// Single JSON-RPC 2.0 MCP session (stdio child process or Streamable HTTP).
class McpSession {
  McpSession(this.config);

  final McpServerConfig config;
  Process? _process;
  HttpClient? _httpClient;
  String? _sessionId;
  int _nextId = 1;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  StreamSubscription<String>? _stdoutSub;
  final StringBuffer _stderrBuf = StringBuffer();
  String _recvBuffer = '';
  bool closed = false;

  bool get isConnected => !closed;

  Future<void> start() async {
    if (config.transport == 'stdio') {
      await _startStdio();
    } else {
      _httpClient = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    }
    await _request('initialize', {
      'protocolVersion': '2025-06-18',
      'capabilities': {'tools': {}},
      'clientInfo': {'name': 'Fastel LLM', 'version': '0.3.0'},
    }, timeout: const Duration(seconds: 25));
    await _notify('notifications/initialized', const {});
  }

  Future<void> _startStdio() async {
    if (config.command.trim().isEmpty) {
      throw ArgumentError('MCP command boşdur');
    }
    var exe = config.command.trim();
    final lower = exe.toLowerCase();
    if (Platform.isWindows) {
      if (lower == 'npx') exe = 'npx.cmd';
      if (lower == 'npm') exe = 'npm.cmd';
      if (lower == 'pnpm') exe = 'pnpm.cmd';
    }
    final proc = await Process.start(
      exe,
      config.args,
      includeParentEnvironment: true,
      runInShell: false,
    );
    _process = proc;

    _stdoutSub = proc.stdout.transform(const Utf8Decoder(allowMalformed: true)).listen(
      (chunk) {
        _recvBuffer += chunk;
        // Support both newline-delimited JSON (MCP stdio spec) and LSP-style
        // Content-Length framing.
        while (true) {
          final headerEnd = _recvBuffer.indexOf('\r\n\r\n');
          if (_recvBuffer.toLowerCase().startsWith('content-length:') &&
              headerEnd >= 0) {
            final headerBlock = _recvBuffer.substring(0, headerEnd);
            final m = RegExp(r'Content-Length:\s*(\d+)', caseSensitive: false)
                .firstMatch(headerBlock);
            if (m != null) {
              final len = int.tryParse(m.group(1)!) ?? 0;
              final bodyStart = headerEnd + 4;
              final bodyBytes = utf8.encode(_recvBuffer.substring(bodyStart));
              if (bodyBytes.length < len) break;
              final body = utf8.decode(
                bodyBytes.sublist(0, len),
                allowMalformed: true,
              );
              _recvBuffer = _recvBuffer.substring(bodyStart + len);
              _handleMessage(body.trim());
              continue;
            }
          }
          final nl = _recvBuffer.indexOf('\n');
          if (nl < 0) break;
          final line = _recvBuffer.substring(0, nl).trim();
          _recvBuffer = _recvBuffer.substring(nl + 1);
          if (line.isNotEmpty) _handleMessage(line);
        }
      },
      onError: (_) {},
      onDone: () {
        for (final c in _pending.values) {
          if (!c.isCompleted) c.completeError(StateError('MCP proses bağlandı: ${_stderrBuf.toString().trim()}'));
        }
        _pending.clear();
      },
    );
    proc.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen((s) {
      if (_stderrBuf.length > 8192) return;
      _stderrBuf.write(s);
    });
    proc.exitCode.then((code) {
      closed = true;
      for (final c in _pending.values) {
        if (!c.isCompleted) c.completeError(StateError('MCP çıxış kodu: $code'));
      }
      _pending.clear();
    });
  }

  void _handleMessage(String line) {
    if (line.isEmpty || line.startsWith('Content-Length')) return;
    Map<String, dynamic> msg;
    try {
      final d = jsonDecode(line);
      if (d is! Map) return;
      msg = d.cast<String, dynamic>();
    } catch (_) {
      return;
    }
    if (msg.containsKey('id') && (msg.containsKey('result') || msg.containsKey('error'))) {
      final id = msg['id'];
      final completer = id is int ? _pending.remove(id) : null;
      if (completer != null && !completer.isCompleted) {
        final err = msg['error'];
        if (err is Map) {
          completer.completeError(StateError(err['message']?.toString() ?? 'MCP error'));
        } else {
          final res = msg['result'];
          completer.complete(res is Map ? res.cast<String, dynamic>() : <String, dynamic>{});
        }
      }
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Map<String, dynamic> params, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final id = _nextId++;
    if (config.transport == 'stdio') {
      final completer = Completer<Map<String, dynamic>>();
      _pending[id] = completer;
      final proc = _process;
      if (proc == null) throw StateError('MCP proses başlamayıb');
      proc.stdin.add(utf8.encode('${jsonEncode({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params})}\n'));
      await proc.stdin.flush();
      return completer.future.timeout(timeout, onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('MCP $method vaxt aşımı');
      });
    }
    return _httpRpc({
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': params,
    }, timeout: timeout);
  }

  Future<void> _notify(String method, Map<String, dynamic> params) async {
    final payload = {'jsonrpc': '2.0', 'method': method, 'params': params};
    if (config.transport == 'stdio') {
      final proc = _process;
      if (proc == null) return;
      proc.stdin.add(utf8.encode('${jsonEncode(payload)}\n'));
      await proc.stdin.flush();
    } else {
      try {
        await _httpRpc(payload, expectResponse: false, timeout: const Duration(seconds: 10));
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>> _httpRpc(
    Map<String, dynamic> payload, {
    bool expectResponse = true,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final client = _httpClient;
    if (client == null) throw StateError('HTTP client hazır deyil');
    final uri = Uri.parse(config.url);
    final req = await client.postUrl(uri).timeout(timeout);
    req.headers.set('Content-Type', 'application/json');
    req.headers.set('Accept', 'application/json, text/event-stream');
    if (_sessionId != null) req.headers.set('Mcp-Session-Id', _sessionId!);
    final body = jsonEncode(payload);
    req.contentLength = utf8.encode(body).length;
    req.write(body);
    final res = await req.close().timeout(timeout);
    final sid = res.headers.value('mcp-session-id');
    if (sid != null && sid.isNotEmpty) _sessionId = sid;
    final text = await res.transform(const Utf8Decoder(allowMalformed: true)).join();
    if (res.statusCode >= 400) {
      throw HttpException('HTTP ${res.statusCode}: ${text.substring(0, text.length.clamp(0, 200))}', uri: uri);
    }
    if (!expectResponse || text.trim().isEmpty) return {};
    final contentType = res.headers.contentType?.mimeType ?? '';
    if (contentType.contains('text/event-stream') || text.contains('data:')) {
      Map<String, dynamic>? result;
      for (final event in text.split(RegExp(r'\r?\n\r?\n'))) {
        final dataLines = event
            .split(RegExp(r'\r?\n'))
            .where((l) => l.startsWith('data:'))
            .map((l) => l.substring(5).trim())
            .join();
        if (dataLines.isEmpty) continue;
        try {
          final decoded = jsonDecode(dataLines);
          if (decoded is Map && decoded['id'] == payload['id']) {
            result = decoded.cast<String, dynamic>();
            break;
          }
          result ??= decoded is Map ? decoded.cast<String, dynamic>() : null;
        } catch (_) {}
      }
      if (result == null) throw StateError('MCP SSE cavabı tapılmadı');
      final err = result['error'];
      if (err is Map) throw StateError(err['message']?.toString() ?? 'MCP error');
      final r = result['result'];
      return r is Map ? r.cast<String, dynamic>() : {};
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) return {};
    final err = decoded['error'];
    if (err is Map) throw StateError(err['message']?.toString() ?? 'MCP error');
    final r = decoded['result'];
    return r is Map ? r.cast<String, dynamic>() : {};
  }

  Future<List<Map<String, dynamic>>> listTools() async {
    final all = <Map<String, dynamic>>[];
    String? cursor;
    for (var page = 0; page < 5; page++) {
      final listParams = <String, dynamic>{};
      if (cursor != null) listParams['cursor'] = cursor;
      final res = await _request('tools/list', listParams);
      final tools = res['tools'];
      if (tools is List) {
        for (final t in tools.whereType<Map>()) {
          all.add(t.cast<String, dynamic>());
        }
      }
      final next = res['nextCursor']?.toString();
      if (next == null || next.isEmpty) break;
      cursor = next;
    }
    return all;
  }

  Future<String> callTool(String name, Map<String, dynamic> args) async {
    final res = await _request(
      'tools/call',
      {'name': name, 'arguments': args},
      timeout: const Duration(seconds: 60),
    );
    final buf = StringBuffer();
    final content = res['content'];
    if (content is List) {
      for (final c in content.whereType<Map>()) {
        final type = c['type']?.toString();
        if (type == 'text') {
          buf.writeln(c['text']?.toString() ?? '');
        } else if (type == 'image') {
          buf.writeln('[şəkil bazadan alındı: ${(c['data']?.toString().length ?? 0)} simvol]');
        } else if (type == 'resource') {
          buf.writeln(c['resource']?.toString() ?? '');
        }
      }
    } else if (res['structuredContent'] != null) {
      buf.writeln(jsonEncode(res['structuredContent']));
    }
    final isError = res['isError'] == true;
    final text = buf.toString().trim();
    if (text.isEmpty) return isError ? '(MCP aləti xəta qaytardı)' : '(boş nəticə)';
    return isError ? '[xəta] $text' : text;
  }

  Future<void> dispose() async {
    closed = true;
    try {
      if (config.transport == 'stdio') {
        final proc = _process;
        if (proc != null) {
          await proc.stdin.close();
          proc.kill();
        }
      } else if (_sessionId != null) {
        try {
          final req = await _httpClient?.deleteUrl(Uri.parse(config.url));
          req?.headers.set('Mcp-Session-Id', _sessionId!);
          await req?.close().timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
      await _stdoutSub?.cancel();
      _httpClient?.close(force: true);
      for (final c in _pending.values) {
        if (!c.isCompleted) c.completeError(StateError('MCP bağlantısı bağlandı'));
      }
      _pending.clear();
    } catch (_) {}
  }
}

class McpServerRuntime {
  McpServerRuntime(this.config);
  final McpServerConfig config;
  McpSession? session;
  List<Map<String, dynamic>> tools = const [];
  String status = 'off'; // off | connecting | ready | error
  String? error;
}

/// Manages configured MCP servers and exposes their tools to [AgentTools].
class McpManager extends ChangeNotifier {
  final List<McpServerRuntime> servers = [];
  final Map<String, ({McpSession session, String toolName})> _routes = {};

  File get _file =>
      File('${AppPaths.dataDir.path}${Platform.pathSeparator}mcp_servers.json');

  Future<void> load() async {
    try {
      if (await _file.exists()) {
        final raw = jsonDecode(await _file.readAsString());
        if (raw is List) {
          servers.addAll(raw.whereType<Map<Object?, Object?>>().map(
              (m) => McpServerRuntime(McpServerConfig.fromJson(m.cast<String, Object?>()))));
        }
      }
    } catch (_) {}
    _wireAgentHooks();
    notifyListeners();
  }

  Future<void> addServer(McpServerConfig config) async {
    servers.add(McpServerRuntime(config));
    await _save();
    notifyListeners();
  }

  Future<void> removeServer(String id) async {
    final idx = servers.indexWhere((s) => s.config.id == id);
    if (idx < 0) return;
    await _disconnectRuntime(servers[idx]);
    servers.removeAt(idx);
    _wireAgentHooks();
    await _save();
    notifyListeners();
  }

  Future<void> connect(String id) async {
    final idx = servers.indexWhere((s) => s.config.id == id);
    if (idx < 0) return;
    final rt = servers[idx];
    if (rt.status == 'connecting') return;
    if (rt.session != null) await _disconnectRuntime(rt);
    rt.status = 'connecting';
    rt.error = null;
    notifyListeners();
    try {
      final session = McpSession(rt.config);
      await session.start();
      final tools = await session.listTools();
      rt.session = session;
      rt.tools = tools;
      rt.status = 'ready';
    } catch (e) {
      rt.status = 'error';
      rt.error = e.toString();
      try {
        await rt.session?.dispose();
      } catch (_) {}
      rt.session = null;
    }
    _wireAgentHooks();
    notifyListeners();
  }

  Future<void> disconnect(String id) async {
    final idx = servers.indexWhere((s) => s.config.id == id);
    if (idx < 0) return;
    await _disconnectRuntime(servers[idx]);
    _wireAgentHooks();
    notifyListeners();
  }

  Future<void> connectEnabled() async {
    for (final rt in servers) {
      if (rt.config.enabled && rt.config.transport == 'http') {
        unawaited(connect(rt.config.id));
      }
    }
  }

  Future<void> _disconnectRuntime(McpServerRuntime rt) async {
    try {
      await rt.session?.dispose();
    } catch (_) {}
    rt.session = null;
    rt.tools = const [];
    rt.status = 'off';
    rt.error = null;
  }

  void _wireAgentHooks() {
    _routes.clear();
    final schemas = <Map<String, dynamic>>[];
    for (final rt in servers) {
      if (rt.status != 'ready' || rt.session == null) continue;
      final slug = rt.config.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_]'), '_')
          .replaceAll(RegExp(r'_+'), '_');
      final shortSlug = slug.isEmpty ? rt.config.id.substring(0, 6) : slug;
      for (final t in rt.tools) {
        final name = t['name']?.toString() ?? '';
        if (name.isEmpty) continue;
        final full = 'mcp__${shortSlug}_$name';
        _routes[full] = (session: rt.session!, toolName: name);
        schemas.add({
          'name': full,
          'description': '[${rt.config.name}] ${t['description'] ?? name}',
          'inputSchema': t['inputSchema'],
        });
      }
    }
    if (schemas.isEmpty) {
      if (AgentTools.mcpToolSchemas != null) {
        AgentTools.mcpToolSchemas = null;
        AgentTools.mcpExecutor = null;
      }
      return;
    }
    AgentTools.mcpToolSchemas = () => List<Map<String, dynamic>>.unmodifiable(schemas);
    AgentTools.mcpExecutor = (qualifiedName, args) async {
      final route = _routes[qualifiedName];
      if (route == null) {
        return AgentToolResult(false, 'MCP server bağlı deyil: $qualifiedName');
      }
      try {
        final out = await route.session.callTool(route.toolName, args);
        return AgentToolResult(!out.startsWith('[xəta]'), out);
      } catch (e) {
        return AgentToolResult(false, 'MCP xətası: $e');
      }
    };
  }

  Future<void> _save() async {
    try {
      await AppPaths.dataDir.create(recursive: true);
      await _file.writeAsString(jsonEncode(
        servers.map((s) => s.config.toJson()).toList(),
      ));
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final rt in servers) {
      rt.session?.dispose();
    }
    super.dispose();
  }
}
