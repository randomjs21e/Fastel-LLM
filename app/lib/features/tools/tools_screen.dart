import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/agent_tools.dart';
import '../../core/app_state.dart';
import '../../core/platform/app_paths.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/tools/math_eval.dart';
import '../../core/tools/mcp_client.dart';
import '../../core/tools/tools_store.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  int _sub = 0;
  static const _tabs = [
    (label: 'Tapşırıqlar', icon: Icons.check_circle_outline_rounded),
    (label: 'Qeydlər', icon: Icons.sticky_note_2_outlined),
    (label: 'Hesablayıcı', icon: Icons.calculate_outlined),
    (label: 'Fayllar', icon: Icons.folder_open_rounded),
    (label: 'MCP', icon: Icons.hub_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bg,
      appBar: AppBar(title: const Text('Alətlər')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Row(
              children: [
                for (var i = 0; i < _tabs.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Material(
                    color: _sub == i ? context.fg : context.card,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _sub = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _sub == i ? context.fg : context.line),
                        ),
                        child: Row(
                          children: [
                            Icon(_tabs[i].icon, size: 15, color: _sub == i ? context.bg : context.sub),
                            const SizedBox(width: 6),
                            Text(
                              _tabs[i].label,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _sub == i ? context.bg : context.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _sub,
              children: const [
                _TasksPane(),
                _NotesPane(),
                _CalculatorPane(),
                _SandboxFilesPane(),
                _McpPane(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TasksPane extends StatefulWidget {
  const _TasksPane();

  @override
  State<_TasksPane> createState() => _TasksPaneState();
}

class _TasksPaneState extends State<_TasksPane> {
  final _title = TextEditingController();
  final _due = TextEditingController();
  String _filter = 'all';

  @override
  void dispose() {
    _title.dispose();
    _due.dispose();
    super.dispose();
  }

  Future<void> _add(AppState state) async {
    final t = _title.text.trim();
    if (t.isEmpty) return;
    _title.clear();
    final due = _due.text;
    _due.clear();
    await state.tools.addTask(t, due: due);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final store = state.tools;
    final all = store.tasks;
    final shown = switch (_filter) {
      'active' => all.where((t) => !t.done).toList(),
      'done' => all.where((t) => t.done).toList(),
      _ => all,
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _title,
                          onSubmitted: (_) => _add(state),
                          decoration: const InputDecoration(hintText: 'Yeni tapşırıq... (agent də görür)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _due,
                          onSubmitted: (_) => _add(state),
                          decoration: const InputDecoration(hintText: 'Müddət (istəyə bağlı)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => _add(state),
                        child: const Icon(Icons.add_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterChip(label: 'Hamısı (${all.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                        const SizedBox(width: 6),
                        _FilterChip(label: 'Aktiv (${store.activeTaskCount})', selected: _filter == 'active', onTap: () => setState(() => _filter = 'active')),
                        const SizedBox(width: 6),
                        _FilterChip(label: 'Bitmiş', selected: _filter == 'done', onTap: () => setState(() => _filter = 'done')),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => store.clearDoneTasks(),
                          child: const Text('Bitmişləri təmizlə', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? _EmptyHint(
                      icon: Icons.task_alt_rounded,
                      text: 'Tapşırıq yoxdur. Buradan əlavə edin və ya agent rejimində yazın:\n“Sabah üçün tapşırıq əlavə et”',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final item = shown[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Checkbox(
                                value: item.done,
                                onChanged: (_) => store.toggleTask(item.id),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        decoration: item.done ? TextDecoration.lineThrough : null,
                                        color: item.done ? context.sub : context.fg,
                                      ),
                                    ),
                                    if (item.due.isNotEmpty)
                                      Text(item.due, style: TextStyle(fontSize: 11.5, color: context.accentInk)),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Sil',
                                icon: Icon(Icons.delete_outline_rounded, size: 19, color: context.sub),
                                onPressed: () => store.deleteTask(item.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotesPane extends StatefulWidget {
  const _NotesPane();
  @override
  State<_NotesPane> createState() => _NotesPaneState();
}

class _NotesPaneState extends State<_NotesPane> {
  String _query = '';

  Future<void> _openEditor(BuildContext context, ToolsStore store, [AgentNoteItem? existing]) async {
    final titleC = TextEditingController(text: existing?.title ?? '');
    final bodyC = TextEditingController(text: existing?.body ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Yeni qeyd' : 'Qeydi redaktə et'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleC, decoration: const InputDecoration(hintText: 'Başlıq')),
              const SizedBox(height: 10),
              TextField(
                controller: bodyC,
                maxLines: 7,
                minLines: 4,
                decoration: const InputDecoration(hintText: 'Qeyd mətni...'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bağla')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Saxla')),
        ],
      ),
    );
    if (saved == true) {
      final t = titleC.text.trim();
      final b = bodyC.text;
      if (existing == null) {
        if (t.isNotEmpty || b.trim().isNotEmpty) await store.addNote(t, b);
      } else {
        await store.updateNote(existing.id, title: t.isEmpty ? existing.title : t, body: b);
      }
    }
    titleC.dispose();
    bodyC.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).tools;
    final notes = store.searchNotes(_query);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Qeydlərdə axtar...',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _openEditor(context, store),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Qeyd'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? _EmptyHint(
                      icon: Icons.note_alt_outlined,
                      text: 'Qeyd yoxdur. Agent rejimində də deyə bilərsiniz:\n“Bakı səfəri üçün qeyd yaz: pasport və biletləri götür”',
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth > 600;
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                          itemCount: notes.length,
                          itemBuilder: (context, i) {
                            final n = notes[i];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => _openEditor(context, store, n),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                          ),
                                          IconButton(
                                            tooltip: 'Paylaş / ixrac',
                                            iconSize: 18,
                                            icon: Icon(Icons.share_outlined, size: 17, color: context.sub),
                                            onPressed: () => AppPaths.shareText('${n.title}\n\n${n.body}', subject: n.title),
                                          ),
                                          IconButton(
                                            tooltip: 'Sil',
                                            icon: Icon(Icons.delete_outline_rounded, size: 18, color: context.sub),
                                            onPressed: () => store.deleteNote(n.id),
                                          ),
                                        ],
                                      ),
                                      Text(n.body, maxLines: wide ? 5 : 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.sub, height: 1.45)),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalculatorPane extends StatefulWidget {
  const _CalculatorPane();
  @override
  State<_CalculatorPane> createState() => _CalculatorPaneState();
}

class _CalculatorPaneState extends State<_CalculatorPane> {
  final _exprC = TextEditingController();
  final _unitValC = TextEditingController(text: '1');
  bool _converter = false;
  String _calcResult = '';
  final List<String> _history = [];

  String _group = 'len';
  String _from = 'km';
  String _to = 'mile';
  static const _groups = <String, (String, List<String>)>{
    'len': ('Uzunluq', ['mm', 'cm', 'm', 'km', 'inch', 'ft', 'mile']),
    'mass': ('Kütlə', ['g', 'kg', 't', 'lb', 'oz']),
    'temp': ('Temperatur', ['c', 'f', 'k']),
    'data': ('Data', ['b', 'kb', 'mb', 'gb', 'tb']),
    'speed': ('Sürət', ['ms', 'kmh', 'mph']),
  };

  @override
  void dispose() {
    _exprC.dispose();
    _unitValC.dispose();
    super.dispose();
  }

  void _press(String key) {
    final text = _exprC.text;
    if (key == 'C') {
      _exprC.clear();
      setState(() => _calcResult = '');
      return;
    }
    if (key == '⌫') {
      if (text.isNotEmpty) _exprC.text = text.substring(0, text.length - 1);
      setState(() {});
      return;
    }
    if (key == '=') {
      try {
        final val = evaluateMath(text);
        final formatted = formatMathResult(val);
        setState(() {
          _calcResult = '$text = $formatted';
          _history.insert(0, _calcResult);
          if (_history.length > 12) _history.removeLast();
          _exprC.text = formatted;
          _exprC.selection = TextSelection.collapsed(offset: _exprC.text.length);
        });
      } on MathEvalException catch (e) {
        setState(() => _calcResult = e.message);
      }
      return;
    }
    final insert = switch (key) {
      '√' => 'sqrt(',
      '×' => '*',
      '÷' => '/',
      '−' => '-',
      _ => key,
    };
    final sel = _exprC.selection;
    final pos = (sel.start >= 0 && sel.start <= text.length) ? sel.start : text.length;
    final next = text.substring(0, pos) + insert + text.substring(pos);
    _exprC.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: pos + insert.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    String preview = '';
    if (_exprC.text.trim().isNotEmpty && _calcResult.isEmpty) {
      try {
        preview = '= ${formatMathResult(evaluateMath(_exprC.text))}';
      } catch (_) {}
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Hesablayıcı'), icon: Icon(Icons.calculate_outlined, size: 16)),
                  ButtonSegment(value: true, label: Text('Vahid çevirici'), icon: Icon(Icons.swap_horiz_rounded, size: 16)),
                ],
                selected: {_converter},
                onSelectionChanged: (s) => setState(() => _converter = s.first),
              ),
              const SizedBox(height: 14),
              if (!_converter) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      TextField(
                        controller: _exprC,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _press('='),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, fontFamily: 'JetBrainsMono'),
                        decoration: const InputDecoration(
                          hintText: '0',
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _calcResult.isNotEmpty ? _calcResult : preview,
                        style: TextStyle(fontSize: 14, color: _calcResult.isNotEmpty && _calcResult.contains('= ') ? context.accentInk : context.sub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.85,
                  children: [
                    for (final k in ['C', '(', ')', '⌫', '7', '8', '9', '÷', '4', '5', '6', '×', '1', '2', '3', '−', '0', '.', '%', '+', '√', '^', 'pi', '='])
                      _KeyButton(label: k, onTap: () => _press(k)),
                  ],
                ),
                if (_history.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Son hesablamalar', style: TextStyle(fontSize: 12, color: context.sub, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 6),
                  for (final h in _history.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: InkWell(
                        onTap: () => setState(() {
                          _exprC.text = h.split(' = ').last;
                          _calcResult = '';
                        }),
                        child: Text(h, style: FastelText.mono.copyWith(fontSize: 12, color: context.sub)),
                      ),
                    ),
                ],
              ] else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final g in _groups.entries)
                              _FilterChip(
                                label: g.value.$1,
                                selected: _group == g.key,
                                onTap: () => setState(() {
                                  _group = g.key;
                                  _from = g.value.$2.first;
                                  _to = g.value.$2.last == _from ? g.value.$2[1] : g.value.$2.last;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _unitValC,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Dəyər'),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: _unitDropdown(_from, (v) => setState(() => _from = v))),
                            IconButton(
                              tooltip: 'Yerləri dəyiş',
                              onPressed: () => setState(() {
                                final t = _from;
                                _from = _to;
                                _to = t;
                              }),
                              icon: const Icon(Icons.swap_horiz_rounded),
                            ),
                            Expanded(child: _unitDropdown(_to, (v) => setState(() => _to = v))),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Builder(builder: (context) {
                          final v = double.tryParse(_unitValC.text.replaceAll(',', '.'));
                          final res = v == null ? null : convertUnit(v, _from, _to);
                          return Text(
                            res == null ? '—' : '${formatMathResult(res)} $_to',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: context.accentInk),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _unitDropdown(String value, ValueChanged<String> onChanged) {
    final items = _groups[_group]!.$2;
    return DropdownButtonFormField<String>(
      initialValue: items.contains(value) ? value : items.first,
      items: [for (final u in items) DropdownMenuItem(value: u, child: Text(u))],
      onChanged: (v) { if (v != null) onChanged(v); },
      decoration: const InputDecoration(isDense: true),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isEq = label == '=';
    final isOp = ['÷', '×', '−', '+', 'C', '⌫', '^', '√'].contains(label);
    return Material(
      color: isEq ? context.fg : (isOp ? context.fill : context.card),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: isEq ? context.bg : context.fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _SandboxFilesPane extends StatefulWidget {
  const _SandboxFilesPane();
  @override
  State<_SandboxFilesPane> createState() => _SandboxFilesPaneState();
}

class _SandboxFilesPaneState extends State<_SandboxFilesPane> {
  Future<List<FileSystemEntity>>? _future;

  Future<List<FileSystemEntity>> _load() async {
    final dir = Directory(AgentTools.sandboxPath);
    await dir.create(recursive: true);
    final items = await dir.list().toList();
    items.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return items;
  }

  void _refresh() => setState(() => _future = _load());

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<void> _createDialog() async {
    final nameC = TextEditingController();
    final bodyC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sandbox-a fayl yaz'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameC, decoration: const InputDecoration(hintText: 'Fayl adı (məs. qeyd.md)')),
              const SizedBox(height: 10),
              TextField(controller: bodyC, maxLines: 6, minLines: 3, decoration: const InputDecoration(hintText: 'Məzmun...')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ləğv et')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yaz')),
        ],
      ),
    );
    if (ok == true && nameC.text.trim().isNotEmpty) {
      await AgentTools.execute('write_file', {'path': nameC.text.trim(), 'content': bodyC.text});
      _refresh();
    }
    nameC.dispose();
    bodyC.dispose();
  }

  Future<void> _preview(FileSystemEntity entity) async {
    final isDir = entity is Directory;
    String content = '';
    if (!isDir) {
      try {
        final f = File(entity.path);
        content = await f.readAsString();
        if (content.length > 12000) content = '${content.substring(0, 12000)}\n... (qısaldıldı)';
      } catch (e) {
        content = 'Binari və ya oxunmayan fayl: $e';
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(entity.path.split(Platform.pathSeparator).last),
        content: SizedBox(
          width: 520,
          height: 360,
          child: isDir
              ? Text('Qovluq: ${entity.path}')
              : SingleChildScrollView(child: SelectableText(content, style: FastelText.mono.copyWith(fontSize: 12))),
        ),
        actions: [
          if (!Platform.isAndroid && !Platform.isIOS)
            TextButton(
              onPressed: () => AppPaths.openInSystem(entity.path),
              child: const Text('Sistemdə aç'),
            ),
          if (!isDir)
            TextButton(
              onPressed: () {
                AppPaths.shareText(content, subject: entity.path.split(Platform.pathSeparator).last);
                Navigator.pop(ctx);
              },
              child: const Text('Paylaş'),
            ),
          if (!isDir)
            TextButton(
              onPressed: () async {
                try {
                  await entity.delete();
                } catch (_) {}
                if (ctx.mounted) Navigator.pop(ctx);
                _refresh();
              },
              child: Text('Sil', style: TextStyle(color: FastelPalette.danger)),
            ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Bağla')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AgentTools.sandboxPath,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: FastelText.mono.copyWith(fontSize: 10.5, color: context.sub),
                ),
              ),
              IconButton(tooltip: 'Yenilə', onPressed: _refresh, icon: const Icon(Icons.refresh_rounded, size: 19)),
              IconButton(tooltip: 'Fayl yarat', onPressed: _createDialog, icon: const Icon(Icons.note_add_outlined, size: 19)),
              if (!Platform.isAndroid)
                IconButton(tooltip: 'Qovluğu aç', onPressed: () => AppPaths.openInSystem(AgentTools.sandboxPath), icon: const Icon(Icons.open_in_new_rounded, size: 18)),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<FileSystemEntity>>(
            future: _future,
            builder: (context, snap) {
              final items = snap.data ?? const [];
              if (items.isEmpty) {
                return _EmptyHint(
                  icon: Icons.folder_open_rounded,
                  text: 'Sandbox qovluğu boşdur. Agent “write_file” ilə yazdığı və ya brauzer üçün saxlanılan HTML faylları burada görünür.',
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final e = items[i];
                  final name = e.path.split(Platform.pathSeparator).last;
                  return ListTile(
                    dense: true,
                    leading: Icon(e is Directory ? Icons.folder_outlined : Icons.description_outlined, size: 20),
                    title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(e is Directory ? 'Qovluq' : '${e.statSync().size} bayt', style: TextStyle(fontSize: 11, color: context.sub)),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                    onTap: () => _preview(e),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _McpPane extends StatelessWidget {
  const _McpPane();

  Future<void> _addDialog(BuildContext context, McpManager mcp) async {
    final nameC = TextEditingController();
    final urlC = TextEditingController();
    final cmdC = TextEditingController(text: Platform.isWindows ? 'npx' : 'npx');
    final argsC = TextEditingController();
    var transport = 'http';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('MCP server əlavə et'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: [
                    const ButtonSegment(value: 'http', label: Text('HTTP (bütün platformalar)')),
                    if (!Platform.isAndroid) const ButtonSegment(value: 'stdio', label: Text('Lokal (stdio)')),
                  ],
                  selected: {transport},
                  onSelectionChanged: (s) => setLocal(() => transport = s.first),
                ),
                const SizedBox(height: 12),
                TextField(controller: nameC, decoration: const InputDecoration(labelText: 'Ad (məs. filesystem, web)')),
                const SizedBox(height: 10),
                if (transport == 'http') ...[
                  TextField(
                    controller: urlC,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'MCP Streamable HTTP URL',
                      hintText: 'http://192.168.1.50:8000/mcp',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    Platform.isAndroid
                        ? 'Mobil üçün eyni Wi-Fi-dəki kompüterdə işləyən MCP HTTP serverin IP ünvanını yazın.'
                        : 'Lokal və ya uzaq Streamable HTTP / SSE uyğun MCP server ünvanı.',
                    style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                  ),
                ] else ...[
                  TextField(controller: cmdC, decoration: const InputDecoration(labelText: 'Əmr (məs. npx, uvx, python)')),
                  const SizedBox(height: 10),
                  TextField(controller: argsC, decoration: const InputDecoration(labelText: 'Arqumentlər (boşluqla ayrılmış)', hintText: '-y paket_adı')),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ləğv et')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Əlavə et')),
          ],
        ),
      ),
    );
    if (ok == true && nameC.text.trim().isNotEmpty) {
      final args = argsC.text.trim().isEmpty
          ? <String>[]
          : argsC.text.trim().split(RegExp(r'\s+'));
      final cfg = McpServerConfig(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: nameC.text.trim(),
        transport: transport,
        url: urlC.text.trim(),
        command: cmdC.text.trim(),
        args: args,
      );
      if (transport == 'http' && cfg.url.isEmpty) return;
      if (transport == 'stdio' && cfg.command.isEmpty) return;
      await mcp.addServer(cfg);
      unawaited(mcp.connect(cfg.id));
    }
    nameC.dispose();
    urlC.dispose();
    cmdC.dispose();
    argsC.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mcp = AppScope.of(context).mcp;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.line),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: context.accentInk),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bağlanan MCP serverlərin alətləri avtomatik olaraq Agent rejiminə əlavə olunur (mcp__...). '
                      'HTTP serverlər Android telefonda da işləyir. Söhbət üçün internet yox, yalnız serverə şəbəkə lazımdır.',
                      style: TextStyle(fontSize: 12, height: 1.45, color: context.sub),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => _addDialog(context, mcp),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('MCP server əlavə et'),
              ),
            ),
            const SizedBox(height: 12),
            if (mcp.servers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: _EmptyHint(icon: Icons.hub_outlined, text: 'Hələ MCP server əlavə edilməyib. Tapşırıqlar və qeydlər agent tərəfindən hazırda istifadə olunur.'),
              )
            else
              for (final rt in mcp.servers)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ExpansionTile(
                    leading: CircleAvatar(
                      radius: 5,
                      backgroundColor: switch (rt.status) {
                        'ready' => FastelPalette.success,
                        'connecting' => FastelPalette.accent,
                        'error' => FastelPalette.danger,
                        _ => context.sub,
                      },
                    ),
                    title: Text(rt.config.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    subtitle: Text(
                      switch (rt.status) {
                        'ready' => 'Bağlı · ${rt.tools.length} alət',
                        'connecting' => 'Qoşulur...',
                        'error' => 'Xəta: ${rt.error ?? ""}',
                        _ => 'Bağlı deyil · ${rt.config.transport.toUpperCase()}',
                      },
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: context.sub),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (rt.tools.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final t in rt.tools)
                                    Chip(
                                      label: Text(t['name']?.toString() ?? '', style: const TextStyle(fontSize: 11)),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                ],
                              ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (rt.status == 'ready')
                                  OutlinedButton.icon(
                                    onPressed: () => mcp.disconnect(rt.config.id),
                                    icon: const Icon(Icons.link_off_rounded, size: 16),
                                    label: const Text('Ayır'),
                                  )
                                else
                                  FilledButton.icon(
                                    onPressed: rt.status == 'connecting' ? null : () => mcp.connect(rt.config.id),
                                    icon: const Icon(Icons.link_rounded, size: 16),
                                    label: const Text('Qoşul'),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () => mcp.removeServer(rt.config.id),
                                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                                  label: const Text('Sil'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.fill : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? context.sub : context.line),
          ),
          child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: context.sub),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: context.sub, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
