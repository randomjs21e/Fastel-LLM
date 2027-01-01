import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'platform/app_paths.dart';
import 'tools/math_eval.dart';
import 'tools/tools_store.dart';

/// Result of one local agent tool invocation.
class AgentToolResult {
  const AgentToolResult(this.ok, this.output);
  final bool ok;
  final String output;
}

/// Cross-platform local tools for Agent mode (desktop + Android).
///
/// Reads are limited to the user's home (desktop) and the Fastel data folder;
/// writes are confined to a dedicated sandbox folder inside app data.
/// [ToolsStore] and MCP hooks are injected at startup so the agent and the
/// "Alətlər" UI tab operate on the exact same data.
abstract final class AgentTools {
  static ToolsStore? toolsStore;

  /// Injected by McpManager when MCP servers connect (avoids circular imports).
  static List<Map<String, dynamic>> Function()? mcpToolSchemas;
  static Future<AgentToolResult> Function(String tool, Map<String, dynamic> args)? mcpExecutor;

  static bool get isMobile => Platform.isAndroid || Platform.isIOS;

  static String get _home =>
      Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;

  static String get _dataDir {
    try {
      return AppPaths.dataDir.path;
    } catch (_) {
      return sandboxFallbackDir;
    }
  }

  static String get sandboxFallbackDir =>
      '$_home${Platform.pathSeparator}.fastel';

  /// Test override for the sandbox location.
  static String? debugSandboxDir;

  static String get sandboxPath =>
      debugSandboxDir ?? '$_dataDir${Platform.pathSeparator}agent_files';

  static List<String> get availableToolNames => [
        'datetime',
        'calculator',
        'unit_convert',
        'note_add',
        'note_list',
        'note_delete',
        'task_add',
        'task_list',
        'task_toggle',
        'task_delete',
        'weather',
        'web_fetch',
        'system_info',
        'list_dir',
        'read_file',
        'search_files',
        'write_file',
        if (!isMobile) 'run_python',
      ];

  static String get systemInstructions {
    final mobileNote = isMobile
        ? 'You are on an Android phone: run_python is NOT available; use calculator/unit_convert/datetime/notes/tasks/weather/web_fetch or sandbox files.'
        : 'run_python is available with a 20s timeout in the sandbox cwd (not an OS-level sandbox).';
    final mcpExtra = mcpToolSchemas?.call() ?? const [];
    final buf = StringBuffer('''
You can use local tools when the user asks you to act on files, tasks, notes, calculations, weather, web pages, or system info.
To call a tool, reply with ONE JSON object only (no extra prose):
{"tool":"tool_name","args":{...}}

Available tools:
- datetime      args: {}
- calculator    args: {"expression":"(125*4)-18"}   (supports + - * / % ^ sqrt sin cos pi)
- unit_convert  args: {"value":5,"from":"km","to":"mile"}   (length/mass/temp/data/speed; c,f,k,cm,m,km,kg,g,lb,mb,gb,kmh etc.)
- note_add      args: {"title":"...","content":"..."}
- note_list     args: {"query":""}   (empty query = all notes)
- note_delete   args: {"title_or_id":"..."}
- task_add      args: {"title":"...","due":"sabah 10:00 (optional)"}
- task_list     args: {"filter":"all|active|done"}
- task_toggle   args: {"id_or_title":"..."}
- task_delete   args: {"id_or_title":"..."}
- weather       args: {"city":"Baku"}   (needs internet; Open-Meteo)
- web_fetch     args: {"url":"https://..."}   (reads a public web page as plain text)
- system_info   args: {}
- list_dir      args: {"path":"..."}
- read_file     args: {"path":"..."}   (text files up to 2 MB)
- search_files  args: {"query":"filename fragment","path":""}
- write_file    args: {"path":"notes.md","content":"..."}   (writes inside Fastel agent sandbox)
$mobileNote

Rules:
- Use a tool ONLY when it helps complete the user's request. For normal chat, answer directly WITHOUT JSON.
- Never invent tool results. After receiving a "Tool result" message, use it to answer the user in Azerbaijani (or the user's language).
- To save a file, use a relative path like "report.md" (stored in the Fastel agent sandbox).
''');
    if (mcpExtra.isNotEmpty) {
      buf.writeln('\nConnected external MCP tools (use exact name with mcp__ prefix):');
      for (final t in mcpExtra) {
        final name = t['name']?.toString() ?? '';
        final desc = (t['description']?.toString() ?? '').replaceAll('\n', ' ');
        final shortDesc = desc.length > 140 ? desc.substring(0, 140) : desc;
        buf.writeln('- $name  $shortDesc');
      }
      buf.writeln('MCP tool args: pass JSON matching the tool description.');
    }
    return buf.toString();
  }

  static Future<AgentToolResult> execute(
    String tool,
    Map<String, dynamic> args,
  ) async {
    final t = tool.trim();
    try {
      if (t.startsWith('mcp__') && mcpExecutor != null) {
        return await mcpExecutor!(t, args);
      }
      switch (t) {
        case 'datetime':
          return _dateTime();
        case 'calculator':
          return _calculator(args);
        case 'unit_convert':
          return _unitConvert(args);
        case 'note_add':
          return await _noteAdd(args);
        case 'note_list':
          return _noteList(args);
        case 'note_delete':
          return await _noteDelete(args);
        case 'task_add':
          return await _taskAdd(args);
        case 'task_list':
          return _taskList(args);
        case 'task_toggle':
          return await _taskToggle(args);
        case 'task_delete':
          return await _taskDelete(args);
        case 'weather':
          return await _weather(args);
        case 'web_fetch':
          return await _webFetch(args);
        case 'system_info':
          return _systemInfo();
        case 'list_dir':
          return await _listDir(args);
        case 'read_file':
          return await _readFile(args);
        case 'search_files':
          return await _searchFiles(args);
        case 'write_file':
          return await _writeFile(args);
        case 'run_python':
          if (isMobile) {
            return const AgentToolResult(
              false,
              'Mobil cihazda Python skript icrası dəstəklənmir. Hesablama üçün calculator, fayl üçün write_file alətini istifadə et.',
            );
          }
          return await _runPython(args);
        default:
          return AgentToolResult(
            false,
            'Naməlum alət: $t. Mövcud alətlər: ${availableToolNames.join(", ")}',
          );
      }
    } catch (e) {
      return AgentToolResult(false, 'Alət xətası: $e');
    }
  }

  static AgentToolResult _dateTime() {
    final now = DateTime.now();
    const days = ['Bazar ertəsi', 'Çərşənbə axşamı', 'Çərşənbə', 'Cümə axşamı', 'Cümə', 'Şənbə', 'Bazar'];
    final dayName = days[(now.weekday - 1).clamp(0, 6)];
    final local = now.toLocal();
    final tz = local.timeZoneName;
    return AgentToolResult(
      true,
      'Tarix: ${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}\n'
      'Saat: ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}\n'
      'Gün: $dayName\nZona: $tz (UTC offset ${local.timeZoneOffset.inHours} saat)',
    );
  }

  static AgentToolResult _calculator(Map<String, dynamic> args) {
    final expr = (args['expression'] ?? args['expr'] ?? '').toString();
    if (expr.trim().isEmpty) return const AgentToolResult(false, 'expression boşdur');
    try {
      final val = evaluateMath(expr);
      return AgentToolResult(true, '$expr = ${formatMathResult(val)}');
    } on MathEvalException catch (e) {
      return AgentToolResult(false, e.message);
    }
  }

  static AgentToolResult _unitConvert(Map<String, dynamic> args) {
    final rawV = args['value'];
    final value = rawV is num ? rawV.toDouble() : double.tryParse(rawV?.toString() ?? '');
    final from = (args['from'] ?? '').toString();
    final to = (args['to'] ?? '').toString();
    if (value == null) return const AgentToolResult(false, 'value ədəd olmalıdır');
    final out = convertUnit(value, from, to);
    if (out == null) {
      return const AgentToolResult(
        false,
        'Bu vahidlər uyğun deyil. Dəstəklənənlər: uzunluq (mm,cm,m,km,inch,ft,mile), kütlə (g,kg,t,lb,oz), temperatur (c,f,k), data (mb,gb,tb), sürət (ms,kmh,mph).',
      );
    }
    return AgentToolResult(true, '$value $from = ${formatMathResult(out)} $to');
  }

  static Future<AgentToolResult> _noteAdd(Map<String, dynamic> args) async {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Qeyd xidməti hazır deyil.');
    final title = (args['title'] ?? '').toString();
    final content = (args['content'] ?? args['body'] ?? '').toString();
    if (content.trim().isEmpty && title.trim().isEmpty) {
      return const AgentToolResult(false, 'Qeyd mətni boşdur');
    }
    final item = await store.addNote(title, content.isEmpty ? title : content);
    return AgentToolResult(true, 'Qeyd saxlanıldı (id: ${item.id}):\n${item.title}\n${item.body}');
  }

  static AgentToolResult _noteList(Map<String, dynamic> args) {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Qeyd xidməti hazır deyil.');
    final items = store.searchNotes((args['query'] ?? '').toString());
    if (items.isEmpty) return const AgentToolResult(true, 'Heç bir qeyd tapılmadı.');
    final buf = StringBuffer('Qeydlər (${items.length}):\n');
    for (final n in items.take(30)) {
      final body = n.body.length > 300 ? '${n.body.substring(0, 300)}...' : n.body;
      buf.writeln('- [${n.id.substring(n.id.length - 6)}] ${n.title}: $body');
    }
    return AgentToolResult(true, buf.toString().trim());
  }

  static Future<AgentToolResult> _noteDelete(Map<String, dynamic> args) async {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Qeyd xidməti hazır deyil.');
    final key = (args['title_or_id'] ?? args['id'] ?? args['title'] ?? '').toString().trim();
    if (key.isEmpty) return const AgentToolResult(false, 'title_or_id boşdur');
    final ok = await store.deleteNote(key);
    return AgentToolResult(ok, ok ? 'Qeyd silindi.' : 'Belə qeyd tapılmadı: $key');
  }

  static Future<AgentToolResult> _taskAdd(Map<String, dynamic> args) async {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Tapşırıq xidməti hazır deyil.');
    final title = (args['title'] ?? args['task'] ?? '').toString().trim();
    if (title.isEmpty) return const AgentToolResult(false, 'Tapşırıq başlığı boşdur');
    final due = (args['due'] ?? '').toString();
    final item = await store.addTask(title, due: due);
    return AgentToolResult(true, 'Tapşırıq əlavə olundu: ${item.title}${item.due.isNotEmpty ? ' (müddət: ${item.due})' : ''}');
  }

  static AgentToolResult _taskList(Map<String, dynamic> args) {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Tapşırıq xidməti hazır deyil.');
    final filter = (args['filter'] ?? 'all').toString().toLowerCase();
    var list = store.tasks;
    if (filter == 'active' || filter == 'aktiv') list = list.where((t) => !t.done).toList();
    if (filter == 'done' || filter == 'bitmiş') list = list.where((t) => t.done).toList();
    if (list.isEmpty) return const AgentToolResult(true, 'Bu siyahıda tapşırıq yoxdur.');
    final buf = StringBuffer('Tapşırıqlar (${list.length}):\n');
    for (final t in list.take(40)) {
      buf.writeln('${t.done ? '[✓]' : '[ ]'} ${t.title}${t.due.isNotEmpty ? ' — ${t.due}' : ''}');
    }
    return AgentToolResult(true, buf.toString().trim());
  }

  static Future<AgentToolResult> _taskToggle(Map<String, dynamic> args) async {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Tapşırıq xidməti hazır deyil.');
    final key = (args['id_or_title'] ?? args['title'] ?? args['id'] ?? '').toString().trim();
    if (key.isEmpty) return const AgentToolResult(false, 'id_or_title boşdur');
    final ok = await store.toggleTask(key);
    return AgentToolResult(ok, ok ? 'Tapşırığın statusu dəyişdirildi.' : 'Belə tapşırıq tapılmadı: $key');
  }

  static Future<AgentToolResult> _taskDelete(Map<String, dynamic> args) async {
    final store = toolsStore;
    if (store == null) return const AgentToolResult(false, 'Tapşırıq xidməti hazır deyil.');
    final key = (args['id_or_title'] ?? args['title'] ?? args['id'] ?? '').toString().trim();
    if (key.isEmpty) return const AgentToolResult(false, 'id_or_title boşdur');
    final ok = await store.deleteTask(key);
    return AgentToolResult(ok, ok ? 'Tapşırıq silindi.' : 'Belə tapşırıq tapılmadı: $key');
  }

  static const Map<int, String> _wmoCodes = {
    0: 'Açıq hava (günəşli)', 1: 'Az buludlu', 2: 'Qismən buludlu', 3: 'Buludlu',
    45: 'Duman', 48: 'Şaxtalı duman', 51: 'Yüngül çiskin yağış', 53: 'Çiskin yağış',
    55: 'Sıx çiskin yağış', 56: 'Donan çiskin yağış', 57: 'Sıx donan çiskin yağış',
    61: 'Zəif yağış', 63: 'Orta yağış', 65: 'Güclü yağış',
    66: 'Donan yağış', 67: 'Sıx donan yağış',
    71: 'Zəif qar yağışı', 73: 'Qar yağışı', 75: 'Güclü qar yağışı',
    77: 'Qar dənəcikləri', 80: 'Qısa yağış yağır', 81: 'Yağış kəsilir', 82: 'Şiddətli leysan',
    85: 'Zəif qar', 86: 'Güclü qar', 95: 'Göy gurultusu (təmpəl)', 96: 'Dolu ilə təmpəl',
    99: 'Güclü dolu ilə təmpəl',
  };

  static Future<AgentToolResult> _weather(Map<String, dynamic> args) async {
    final city = (args['city'] ?? '').toString().trim();
    if (city.isEmpty) return const AgentToolResult(false, 'city boşdur');
    try {
      final geoUri = Uri.parse(
        'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(city)}&count=1&language=az&format=json',
      );
      final geo = await _httpGetJson(geoUri);
      final results = geo['results'];
      if (results is! List || results.isEmpty) {
        return AgentToolResult(false, 'Şəhər tapılmadı: $city');
      }
      final place = results.first as Map<String, dynamic>;
      final lat = (place['latitude'] as num).toDouble();
      final lon = (place['longitude'] as num).toDouble();
      final name = place['name']?.toString() ?? city;
      final country = place['country']?.toString() ?? '';
      final wUri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon'
        '&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m&timezone=auto',
      );
      final w = await _httpGetJson(wUri);
      final cur = w['current'] as Map<String, dynamic>?;
      if (cur == null) return const AgentToolResult(false, 'Hava məlumatı alınmadı.');
      final code = (cur['weather_code'] as num?)?.toInt() ?? -1;
      final desc = _wmoCodes[code] ?? 'Kod $code';
      return AgentToolResult(
        true,
        '$name${country.isNotEmpty ? ', $country' : ''}:\n'
        'Hava: $desc\n'
        'Temperatur: ${cur['temperature_2m']} °C (hiss olunan ${cur['apparent_temperature']} °C)\n'
        'Rütubət: ${cur['relative_humidity_2m']}%\n'
        'Külək: ${cur['wind_speed_10m']} km/saat',
      );
    } on TimeoutException {
      return const AgentToolResult(false, 'Hava məlumatı üçün vaxt aşımı (internet bağlantısını yoxla).');
    } catch (e) {
      return AgentToolResult(false, 'Hava məlumatı alınmadı (internet lazımdır): $e');
    }
  }

  static Future<Map<String, dynamic>> _httpGetJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      req.headers.set('User-Agent', 'FastelLLM/0.3');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: uri);
      final body = await res.transform(const Utf8Decoder(allowMalformed: true)).join();
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  static Future<AgentToolResult> _webFetch(Map<String, dynamic> args) async {
    final raw = (args['url'] ?? '').toString().trim();
    final uri = Uri.tryParse(raw.startsWith('http') ? raw : 'https://$raw');
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return const AgentToolResult(false, 'Keçərli http/https URL daxil edin.');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      req.headers.set('User-Agent', 'Mozilla/5.0 (compatible; FastelLLM/0.3)');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode >= 400) {
        return AgentToolResult(false, 'Server xətası: HTTP ${res.statusCode}');
      }
      final bytes = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          bytes.addAll(chunk.take(1024 * 1024 - bytes.length));
          break;
        }
        bytes.addAll(chunk);
      }
      var text = utf8.decode(bytes, allowMalformed: true);
      if ((res.headers.contentType?.mimeType ?? '').contains('html') || text.contains('<html')) {
        text = htmlToPlainText(text);
      }
      if (text.length > 6000) text = '${text.substring(0, 6000)}\n... (mətn qısaldıldı)';
      return AgentToolResult(true, 'URL: $uri\n\n$text');
    } on TimeoutException {
      return const AgentToolResult(false, 'Veb səhifə vaxtında yüklənmədi (timeout).');
    } catch (e) {
      return AgentToolResult(false, 'Səhifə oxunmadı: $e');
    } finally {
      client.close(force: true);
    }
  }

  static String htmlToPlainText(String html) {
    var s = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<(br|/p|/div|/h[1-6]|/li)[^>]*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ' ');
    const entities = {
      '&nbsp;': ' ', '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'",
    };
    for (final e in entities.entries) {
      s = s.replaceAll(e.key, e.value);
    }
    s = s.replaceAll(RegExp(r'[ \t]+'), ' ');
    s = s.replaceAll(RegExp(r'\n\s*\n+'), '\n\n');
    return s.trim();
  }

  static AgentToolResult _systemInfo() {
    final now = DateTime.now();
    final buf = StringBuffer()
      ..writeln('OS: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
      ..writeln('Cihaz tipi: ${isMobile ? 'Mobil (Android)' : 'Desktop'}')
      ..writeln('CPU nüvələri: ${Platform.numberOfProcessors}')
      ..writeln('Ev qovluğu: $_home')
      ..writeln('Tətbiq məlumat qovluğu: $_dataDir')
      ..writeln('Agent sandbox: $sandboxPath')
      ..writeln('Tarix/vaxt: ${now.toIso8601String()}');
    return AgentToolResult(true, buf.toString().trim());
  }

  static String _expand(String raw) {
    var p = raw.trim();
    if (p.isEmpty) return isMobile ? _dataDir : _home;
    if (p == '~') return isMobile ? _dataDir : _home;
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
    final roots = <String>[_dataDir, sandboxPath];
    if (!isMobile) roots.add(_home);
    return roots;
  }

  static bool _canRead(String path) =>
      _readRoots.any((root) => _under(path, root));

  static Future<AgentToolResult> _listDir(Map<String, dynamic> args) async {
    final raw = (args['path'] ?? '').toString();
    final path = _normalizePath(_expand(raw));
    final resolved = await _resolveLinksBestEffort(path);
    if (!_canRead(path) || !_canRead(resolved)) {
      return AgentToolResult(
          false, 'Bu qovluğa baxmaq icazəsi yoxdur (yalnız ev və Fastel qovluqları).');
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
    var path = _normalizePath(_expand(raw));
    if (!await File(path).exists()) {
      final inSandbox = _normalizePath('$sandboxPath${Platform.pathSeparator}$raw');
      if (await File(inSandbox).exists()) path = inSandbox;
    }
    final resolved = await _resolveLinksBestEffort(path);
    if (!_canRead(path) || !_canRead(resolved)) {
      return const AgentToolResult(
          false, 'Bu faylı oxumaq icazəsi yoxdur (yalnız ev və Fastel qovluqları).');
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

  static Future<AgentToolResult> _searchFiles(Map<String, dynamic> args) async {
    final query = (args['query'] ?? '').toString().trim().toLowerCase();
    if (query.isEmpty) return const AgentToolResult(false, 'query boşdur');
    final baseRaw = (args['path'] ?? '').toString();
    final base = _normalizePath(_expand(baseRaw));
    if (!_canRead(base)) {
      return const AgentToolResult(false, 'Bu qovluqda axtarış icazəsi yoxdur.');
    }
    final matches = <String>[];
    final visited = <String>{};

    Future<void> walk(Directory dir, int depth) async {
      if (matches.length >= 50 || depth > 4) return;
      final key = _norm(dir.path);
      if (!visited.add(key)) return;
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (matches.length >= 50) break;
          final name = entity.path.split(Platform.pathSeparator).last;
          final low = name.toLowerCase();
          if (low.startsWith('.')) continue;
          if (entity is File && low.contains(query)) {
            matches.add(entity.path);
          } else if (entity is Directory) {
            await walk(entity, depth + 1);
          }
        }
      } catch (_) {}
    }

    await walk(Directory(base), 0);
    if (matches.isEmpty) {
      return AgentToolResult(true, 'Heç bir fayl tapılmadı (axtarış: "$query", qovluq: $base).');
    }
    return AgentToolResult(true, 'Tapılan fayllar (${matches.length}):\n${matches.join('\n')}');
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
        : _normalizePath('$sandboxNorm${Platform.pathSeparator}$raw');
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
    } catch (_) {}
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

  /// Strips `<tool_call>` blocks from text so tool calls never appear raw
  /// in the user's chat bubble.
  static String stripToolBlocks(String text) {
    return text
        .replaceAll(RegExp(r'<tool_call>[\s\S]*?(?:</tool_call>|$)', caseSensitive: false), '')
        .replaceAll(RegExp(r'<tool_response>[\s\S]*?</tool_response>', caseSensitive: false), '')
        .replaceAll(RegExp(r'</?(?:tool_call|tool_response)>', caseSensitive: false), '')
        .trim();
  }

  /// Finds the first tool call in a model reply. Supports:
  /// - `<tool_call>{"name":..., "arguments":...}</tool_call>` (Qwen native format)
  /// - {"tool": "...", "args": {...}}
  /// - {"name": "...", "arguments": {...}} (OpenAI / Qwen native JSON)
  static Map<String, dynamic>? extractToolCall(String text) {
    var s = text.trim();
    if (s.isEmpty) return null;

    final tagMatch = RegExp(r'<tool_call>\s*([\s\S]*?)\s*</tool_call>', caseSensitive: false).firstMatch(s);
    if (tagMatch != null) {
      final inner = tagMatch.group(1)!.trim();
      final fromInner = _fromJsonCandidate(inner);
      if (fromInner != null) return fromInner;
    }
    // An unclosed <tool_call> tag from maxTokens cutoff
    final openIdx = s.lastIndexOf('<tool_call>');
    if (openIdx >= 0 && tagMatch == null) {
      final tail = s.substring(openIdx + '<tool_call>'.length).trim();
      final fromTail = _fromJsonCandidate(tail);
      if (fromTail != null) return fromTail;
    }

    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false);
    final m = fence.firstMatch(s);
    if (m != null) {
      final inner = m.group(1)!.trim();
      final fromFence = _fromJsonCandidate(inner);
      if (fromFence != null) return fromFence;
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
            final parsed = _fromJsonCandidate(candidate);
            if (parsed != null) return parsed;
            break;
          }
        }
      }
    }
    return null;
  }

  static const Set<String> _knownToolNames = {
    'datetime',
    'calculator',
    'unit_convert',
    'note_add',
    'note_list',
    'note_delete',
    'task_add',
    'task_list',
    'task_toggle',
    'task_delete',
    'weather',
    'web_fetch',
    'system_info',
    'list_dir',
    'read_file',
    'search_files',
    'write_file',
    'run_python',
  };

  static Map<String, dynamic>? _fromJsonCandidate(String candidate) {
    try {
      final decoded = jsonDecode(candidate.trim());
      if (decoded is! Map) return null;
      final rawTool = decoded['tool'] ?? decoded['name'];
      if (rawTool is String && rawTool.trim().isNotEmpty) {
        final argsRaw = decoded['args'] ?? decoded['arguments'] ?? const <String, dynamic>{};
        final args = <String, dynamic>{};
        if (argsRaw is Map) {
          argsRaw.forEach((k, v) => args[k.toString()] = v);
        } else if (argsRaw is String && argsRaw.trim().isNotEmpty) {
          try {
            final parsedArgs = jsonDecode(argsRaw);
            if (parsedArgs is Map) {
              parsedArgs.forEach((k, v) => args[k.toString()] = v);
            }
          } catch (_) {}
        }
        return {'tool': rawTool.trim(), 'args': args};
      }
      // Single-key shape some models emit instead of {"tool":..., "args":...}:
      // {"write_file": {"path": "a.txt", "content": "..."}}
      if (decoded.length == 1) {
        final key = decoded.keys.first.toString().trim();
        final value = decoded.values.first;
        if (_knownToolNames.contains(key) || key.startsWith('mcp__')) {
          final args = <String, dynamic>{};
          if (value is Map) {
            value.forEach((k, v) => args[k.toString()] = v);
          }
          return {'tool': key, 'args': args};
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
