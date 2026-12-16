import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Result of one local agent tool invocation.
class AgentToolResult {
  const AgentToolResult(this.ok, this.output);
  final bool ok;
  final String output;
}

/// Local desktop tools for Agent mode.
///
/// Reads are limited to the user's home and the Fastel data folder; writes are
/// confined to a dedicated sandbox folder. Python runs with that folder as cwd
/// and a 20 s timeout, but it is NOT an OS-level sandbox.
abstract final class AgentTools {
  static String get _home =>
      Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;

  static String get sandboxPath {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return '$appData\\Fastel\\agent_files';
      }
    }
    return '$_home${Platform.pathSeparator}.fastel${Platform.pathSeparator}agent_files';
  }

  static String get systemInstructions => '''
You can use local desktop tools when the user asks you to inspect or act on files, the system, or a Python calculation.
To call a tool, reply with EXACTLY one JSON object and nothing else:
{"tool":"tool_name","args":{...}}

Available tools:
- system_info  args: {}
- list_dir     args: {"path":"..."}   (empty path = user home folder)
- read_file    args: {"path":"..."}   (text files up to 2 MB)
- write_file   args: {"path":"...","content":"..."}  (writes inside the Fastel LLM agent sandbox; relative paths are inside the sandbox)
- run_python   args: {"code":"..."}   (runs Python with the agent folder as cwd, 20 s timeout; not an OS sandbox)

Rules:
- Use a tool only when needed. For normal questions, answer directly without JSON.
- Never invent tool results. After you receive a "Tool result" message, answer the user in Azerbaijani using it.
- If the user asks to save a file, prefer a relative name like "notes.txt" (it is stored in the agent sandbox).''';

  static Future<AgentToolResult> execute(
    String tool,
    Map<String, dynamic> args,
  ) async {
    try {
      switch (tool.trim()) {
        case 'system_info':
          return _systemInfo();
        case 'list_dir':
          return await _listDir(args);
        case 'read_file':
          return await _readFile(args);
        case 'write_file':
          return await _writeFile(args);
        case 'run_python':
          return await _runPython(args);
        default:
          return AgentToolResult(
            false,
            'Naməlum alət: $tool. Mövcud alətlər: system_info, list_dir, read_file, write_file, run_python.',
          );
      }
    } catch (e) {
      return AgentToolResult(false, 'Alət xətası: $e');
    }
  }

  static AgentToolResult _systemInfo() {
    final now = DateTime.now();
    final buf = StringBuffer()
      ..writeln('OS: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
      ..writeln('CPU nüvələri: ${Platform.numberOfProcessors}')
      ..writeln('Ev qovluğu: $_home')
      ..writeln('İşçi qovluq: ${Directory.current.path}')
      ..writeln('Agent sandbox: $sandboxPath')
      ..writeln('Tarix/vaxt: ${now.toIso8601String()}');
    return AgentToolResult(true, buf.toString().trim());
  }

  static String _expand(String raw) {
    var p = raw.trim();
    if (p.isEmpty) return _home;
    if (p == '~') return _home;
    if (p.startsWith('~/') || p.startsWith('~\\')) {
      p = '$_home${Platform.pathSeparator}${p.substring(2)}';
    }
    return p;
  }

  static bool _isWindowsDrivePath(String p) =>
      p.length >= 2 &&
      ((p.codeUnitAt(0) >= 0x41 && p.codeUnitAt(0) <= 0x5A) ||
          (p.codeUnitAt(0) >= 0x61 && p.codeUnitAt(0) <= 0x7A)) &&
      p[1] == ':';

  /// Normalizes an absolute-ish path lexically (without touching the file
  /// system): splits on both separators, drops `.` segments and collapses `..`
  /// segments so traversal outside allowed roots is detected reliably.
  static String _normalizePath(String path) {
    final sep = Platform.pathSeparator;
    final isWindows = Platform.isWindows;
    var p = path.trim();
    if (p.startsWith('\\\\?\\')) {
      p = p.substring(4);
      if (p.toUpperCase().startsWith('UNC\\')) {
        p = '\\\\${p.substring(4)}';
      }
    }
    String prefix;
    String rest;

    if (p.startsWith('\\\\') || p.startsWith('//')) {
      final parts = p.substring(2).split(RegExp(r'[\\/]+'));
      if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
        prefix = '$sep$sep${parts[0]}$sep${parts[1]}';
        rest = parts.skip(2).join(sep);
      } else {
        prefix = '$sep$sep';
        rest = parts.join(sep);
      }
    } else if (_isWindowsDrivePath(p)) {
      prefix = p.substring(0, 2);
      rest = p.substring(2);
    } else if (p.startsWith('/') || p.startsWith('\\')) {
      if (isWindows) {
        final cwd = _normalizePath(Directory.current.absolute.path);
        prefix = _isWindowsDrivePath(cwd) ? cwd.substring(0, 2) : 'C:';
      } else {
        prefix = '';
      }
      rest = p;
    } else {
      final cwd = _normalizePath(Directory.current.absolute.path);
      if (isWindows) {
        if (_isWindowsDrivePath(cwd)) {
          prefix = cwd.substring(0, 2);
          rest = '${cwd.substring(2)}$sep$p';
        } else {
          final uncParts = cwd
              .substring(cwd.startsWith('$sep$sep') ? 2 : 0)
              .split(RegExp(r'[\\/]+'));
          if (uncParts.length >= 2) {
            prefix = '$sep$sep${uncParts[0]}$sep${uncParts[1]}';
            rest = '${uncParts.skip(2).join(sep)}$sep$p';
          } else {
            prefix = 'C:';
            rest = '$sep$cwd$sep$p';
          }
        }
      } else {
        prefix = '';
        rest = '$cwd/$p';
      }
    }

    final segments = <String>[];
    for (final seg in rest.split(RegExp(r'[\\/]+'))) {
      if (seg.isEmpty || seg == '.') continue;
      if (seg == '..') {
        if (segments.isNotEmpty) segments.removeLast();
        continue;
      }
      segments.add(seg);
    }

    if (prefix.startsWith('$sep$sep')) {
      return segments.isEmpty ? prefix : '$prefix$sep${segments.join(sep)}';
    }
    if (prefix.endsWith(':')) {
      return '$prefix$sep${segments.join(sep)}';
    }
    return '$sep${segments.join(sep)}';
  }

  static String _norm(String path) {
    final p = _normalizePath(path);
    return Platform.isWindows ? p.toLowerCase() : p;
  }

  static bool _under(String path, String root) {
    final p = _norm(path);
    final r = _norm(root);
    if (p == r) return true;
    final prefix =
        r.endsWith(Platform.pathSeparator) ? r : '$r${Platform.pathSeparator}';
    return p.startsWith(prefix);
  }

  /// Best-effort canonicalization of existing paths (and nearest existing
  /// ancestors of paths that do not exist yet) to catch symlink/junction
  /// escapes. Falls back to the lexically normalized path on any error.
  static Future<String> _resolveLinksBestEffort(String path) async {
    final normalized = _normalizePath(path);
    try {
      final type = await FileSystemEntity.type(normalized);
      if (type == FileSystemEntityType.directory) {
        return await Directory(normalized).resolveSymbolicLinks();
      }
      if (type == FileSystemEntityType.file) {
        return await File(normalized).resolveSymbolicLinks();
      }
      if (type == FileSystemEntityType.link) {
        return await Link(normalized).resolveSymbolicLinks();
      }
    } catch (_) {}
    try {
      final sep = Platform.pathSeparator;
      final segments = normalized.split(sep);
      for (var cut = segments.length - 1; cut > 0; cut--) {
        final ancestor = segments.sublist(0, cut).join(sep);
        if (ancestor.isEmpty) continue;
        if (Platform.isWindows && ancestor.endsWith(':')) continue;
        final type = await FileSystemEntity.type(ancestor);
        if (type == FileSystemEntityType.notFound) continue;
        String realAncestor;
        if (type == FileSystemEntityType.directory) {
          realAncestor = await Directory(ancestor).resolveSymbolicLinks();
        } else if (type == FileSystemEntityType.link) {
          realAncestor = await Link(ancestor).resolveSymbolicLinks();
        } else {
          realAncestor = await File(ancestor).resolveSymbolicLinks();
        }
        final tail = segments.sublist(cut);
        return [realAncestor, ...tail].join(sep);
      }
    } catch (_) {}
    return normalized;
  }

  static List<String> get _readRoots {
    final roots = <String>[_home];
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) roots.add('$appData\\Fastel');
    } else {
      roots.add('$_home${Platform.pathSeparator}.fastel');
    }
    return roots;
  }

  static bool _canRead(String path) =>
      _readRoots.any((root) => _under(path, root));

  static Future<AgentToolResult> _listDir(Map<String, dynamic> args) async {
    final raw = (args['path'] ?? '').toString();
    final path = _normalizePath(_expand(raw));
    final resolved = await _resolveLinksBestEffort(path);
    if (!_canRead(path) || !_canRead(resolved)) {
      return const AgentToolResult(
          false, 'Bu qovluğa baxmaq icazəsi yoxdur (yalnız ev qovluğu və Fastel).');
    }
    final dir = Directory(path);
    if (!await dir.exists()) {
      return AgentToolResult(false, 'Qovluq tapılmadı: $path');
    }
    final entries = await dir.list(followLinks: false).take(400).toList();
    entries.sort((a, b) {
      final ad = a is Directory ? 0 : 1;
      final bd = b is Directory ? 0 : 1;
      if (ad != bd) return ad - bd;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });
    final shown = entries.take(200);
    final buf = StringBuffer()..writeln('Qovluq: ${dir.path}');
    for (final e in shown) {
      final name = e.path.split(Platform.pathSeparator).last;
      if (e is Directory) {
        buf.writeln('[QOVLUQ] $name');
      } else if (e is File) {
        try {
          buf.writeln('[FAYL] $name (${await e.length()} bayt)');
        } catch (_) {
          buf.writeln('[FAYL] $name');
        }
      }
    }
    if (entries.length > 200) {
      buf.writeln('... (ilk 200 element göstərildi)');
    }
    return AgentToolResult(true, buf.toString().trim());
  }

  static Future<AgentToolResult> _readFile(Map<String, dynamic> args) async {
    final raw = (args['path'] ?? '').toString();
    if (raw.trim().isEmpty) {
      return const AgentToolResult(false, 'path boşdur');
    }
    final path = _normalizePath(_expand(raw));
    final resolved = await _resolveLinksBestEffort(path);
    if (!_canRead(path) || !_canRead(resolved)) {
      return const AgentToolResult(
          false, 'Bu faylı oxumaq icazəsi yoxdur (yalnız ev qovluğu və Fastel).');
    }
    final file = File(path);
    if (!await file.exists()) {
      return AgentToolResult(false, 'Fayl tapılmadı: $path');
    }
    final len = await file.length();
    if (len > 2 * 1024 * 1024) {
      return AgentToolResult(
          false, 'Fayl çox böyükdür ($len bayt; limit 2 MB).');
    }
    final bytes = await file.readAsBytes();
    var text = utf8.decode(bytes, allowMalformed: true);
    var truncated = false;
    if (text.length > 12000) {
      text = text.substring(0, 12000);
      truncated = true;
    }
    return AgentToolResult(
      true,
      'Fayl: $path\n$text${truncated ? '\n... (qısaldıldı)' : ''}',
    );
  }

  static Future<AgentToolResult> _writeFile(Map<String, dynamic> args) async {
    final raw = (args['path'] ?? '').toString().trim();
    final content = (args['content'] ?? '').toString();
    if (raw.isEmpty) return const AgentToolResult(false, 'path boşdur');
    final sandbox = Directory(sandboxPath);
    await sandbox.create(recursive: true);
    final sandboxNorm = _normalizePath(sandbox.path);
    final isAbs = raw.startsWith('/') ||
        raw.startsWith('\\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(raw);
    final candidate = isAbs
        ? _normalizePath(raw)
        : _normalizePath(
            '$sandboxNorm${Platform.pathSeparator}$raw');
    final resolved = await _resolveLinksBestEffort(candidate);
    if (!_under(candidate, sandboxNorm) || !_under(resolved, sandboxNorm)) {
      return AgentToolResult(
        false,
        'Yalnız agent sandbox qovluğuna yazmaq olar: ${sandbox.path}',
      );
    }
    final target = File(candidate);
    await target.parent.create(recursive: true);
    await target.writeAsString(content, encoding: utf8);
    final bytes = utf8.encode(content).length;
    return AgentToolResult(true, 'Fayl yazıldı: ${target.path} ($bytes bayt)');
  }

  static Future<AgentToolResult> _runPython(Map<String, dynamic> args) async {
    final code = (args['code'] ?? '').toString();
    if (code.trim().isEmpty) {
      return const AgentToolResult(false, 'code boşdur');
    }
    final sandbox = Directory(sandboxPath);
    await sandbox.create(recursive: true);
    final exe = Platform.isWindows ? 'python' : 'python3';
    try {
      final process = await Process.start(
        exe,
        ['-I', '-c', code],
        workingDirectory: sandbox.path,
      );
      final outBuf = StringBuffer();
      final errBuf = StringBuffer();
      const outputLimit = 6000;
      final stdoutDone = _collectStream(process.stdout, outBuf, outputLimit);
      final stderrDone = _collectStream(process.stderr, errBuf, outputLimit);
      final allDone = Future.wait<void>([
        process.exitCode.then((_) {}),
        stdoutDone,
        stderrDone,
      ]);
      try {
        await allDone.timeout(const Duration(seconds: 20));
      } on TimeoutException {
        await _killProcess(process);
        try {
          await allDone.timeout(const Duration(seconds: 3));
        } catch (_) {}
        return const AgentToolResult(
            false, 'Python 20 saniyədən çox işlədi və dayandırıldı.');
      }
      final exitCode = await process.exitCode;
      var out = '${outBuf.toString()}${errBuf.toString()}'.trim();
      if (out.length > outputLimit) {
        out = '${out.substring(0, outputLimit)}\n... (qısaldıldı)';
      }
      final ok = exitCode == 0;
      if (out.isEmpty) out = ok ? '(çıxış yoxdur)' : '(xəta, kod $exitCode)';
      return AgentToolResult(ok, ok ? out : 'exit $exitCode\n$out');
    } on ProcessException catch (e) {
      return AgentToolResult(false, 'Python tapılmadı və ya işə salınmadı: ${e.message}');
    }
  }

  /// Drains a process stream while keeping only the first [limit] characters,
  /// so a verbose child cannot block on a full pipe or exhaust memory.
  static Future<void> _collectStream(
    Stream<List<int>> stream,
    StringBuffer sink,
    int limit,
  ) async {
    try {
      final decoder = const Utf8Decoder(allowMalformed: true);
      await for (final chunk in stream.transform(decoder)) {
        if (sink.length >= limit) continue;
        final remaining = limit - sink.length;
        if (chunk.length <= remaining) {
          sink.write(chunk);
        } else {
          sink.write(chunk.substring(0, remaining));
        }
      }
    } catch (_) {
      // Ignore stream decode/read errors; exit code still determines success.
    }
  }

  static Future<void> _killProcess(Process process) async {
    if (Platform.isWindows) {
      try {
        await Process.run(
          'taskkill',
          ['/PID', '${process.pid}', '/T', '/F'],
        ).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    try {
      process.kill(ProcessSignal.sigkill);
    } catch (_) {}
  }

  /// Finds the first balanced JSON object in a model reply and returns it when
  /// it looks like a tool call (`{"tool": "...", "args": {...}}`).
  static Map<String, dynamic>? extractToolCall(String text) {
    var s = text.trim();
    if (s.isEmpty) return null;
    // Strip markdown code fences if the model wrapped the JSON.
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false);
    final m = fence.firstMatch(s);
    if (m != null) {
      final inner = m.group(1)!.trim();
      if (inner.startsWith('{')) s = inner;
    }
    for (var start = s.indexOf('{'); start >= 0; start = s.indexOf('{', start + 1)) {
      var depth = 0;
      var inString = false;
      var escaped = false;
      for (var i = start; i < s.length; i++) {
        final c = s[i];
        if (inString) {
          if (escaped) {
            escaped = false;
          } else if (c == '\\') {
            escaped = true;
          } else if (c == '"') {
            inString = false;
          }
          continue;
        }
        if (c == '"') {
          inString = true;
        } else if (c == '{') {
          depth++;
        } else if (c == '}') {
          depth--;
          if (depth == 0) {
            final candidate = s.substring(start, i + 1);
            try {
              final decoded = jsonDecode(candidate);
              if (decoded is Map) {
                final tool = decoded['tool'];
                if (tool is String && tool.trim().isNotEmpty) {
                  final argsRaw = decoded['args'];
                  final args = <String, dynamic>{};
                  if (argsRaw is Map) {
                    argsRaw.forEach((k, v) => args[k.toString()] = v);
                  }
                  return {'tool': tool, 'args': args};
                }
              }
            } catch (_) {
              // Not valid JSON; try the next opening brace.
            }
            break;
          }
        }
      }
    }
    return null;
  }
}
