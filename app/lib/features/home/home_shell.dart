import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/conversations.dart';
import '../../core/device_advisor.dart';
import '../../core/theme/palette.dart';
import '../benchmarks/benchmark_screen.dart';
import '../catalog/catalog_screen.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/download_banner.dart';
import '../widgets/fastel_logo.dart';

/// Desktop shell: a compact, Ollama-style sidebar with searchable chat history
/// and small navigation items. Narrow windows get a bottom bar.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const _destinations = [
    (icon: Icons.chat_bubble_outline_rounded, active: Icons.chat_bubble_rounded, label: 'Söhbət'),
    (icon: Icons.memory_rounded, active: Icons.memory_rounded, label: 'Modellər'),
    (icon: Icons.speed_rounded, active: Icons.speed_rounded, label: 'Benchmark'),
    (icon: Icons.tune_rounded, active: Icons.tune_rounded, label: 'Ayarlar'),
  ];

  List<Widget> _screens(int tab) => [
        const ChatScreen(),
        ModelsScreen(visible: tab == 1),
        const BenchmarkScreen(),
        const SettingsScreen(),
      ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final screens = _screens(state.tab);

    if (width >= 720) {
      return Scaffold(
        body: Row(
          children: [
            if (state.sidebarOpen)
              _Sidebar(state: state)
            else
              _SidebarRail(state: state),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outline,
            ),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: IndexedStack(index: state.tab, children: screens),
                  ),
                  const DownloadBanner(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(index: state.tab, children: screens),
          ),
          const DownloadBanner(),
          NavigationBar(
            selectedIndex: state.tab,
            onDestinationSelected: state.selectTab,
            destinations: [
              for (final d in _destinations)
                NavigationDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.active),
                  label: d.label,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Slim rail shown while the sidebar is collapsed. Keeps one visible control
/// to reopen the sidebar from any screen.
class _SidebarRail extends StatelessWidget {
  const _SidebarRail({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      color: FastelPalette.surface,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Tooltip(
            message: 'Sidebar-ı aç',
            child: IconButton(
              onPressed: state.toggleSidebar,
              iconSize: 19,
              icon: const Icon(
                Icons.keyboard_double_arrow_right_rounded,
                color: FastelPalette.text,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Tooltip(
            message: 'Yeni söhbət',
            child: IconButton(
              onPressed: state.startNewChat,
              iconSize: 18,
              icon: const Icon(
                Icons.add_rounded,
                color: FastelPalette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatefulWidget {
  const _Sidebar({required this.state});

  final AppState state;

  @override
  State<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<_Sidebar> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final theme = Theme.of(context);
    final device = state.device;
    final query = _search.text.trim().toLowerCase();
    final all = state.chat.conversations.conversations;
    final conversations = query.isEmpty
        ? all
        : all
            .where((c) =>
                c.title.toLowerCase().contains(query) ||
                c.modelName.toLowerCase().contains(query))
            .toList(growable: false);

    return Container(
      width: 256,
      color: FastelPalette.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Brand row
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
            child: Row(
              children: [
                const FastelLogo(size: 24),
                const SizedBox(width: 8),
                Expanded(child: FastelWordmark(logoSize: 0)),
                Tooltip(
                  message: 'Sidebar-ı bağla',
                  child: IconButton(
                    onPressed: state.toggleSidebar,
                    iconSize: 17,
                    icon: const Icon(
                      Icons.keyboard_double_arrow_left_rounded,
                      color: FastelPalette.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Compact New chat row (desktop toolbar style, not a fat pill)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: _ToolbarRow(
              icon: Icons.add_rounded,
              label: 'Yeni söhbət',
              onTap: state.startNewChat,
            ),
          ),
          // Search chats
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: SizedBox(
              height: 32,
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Söhbətlərdə axtar...',
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: FastelPalette.muted,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 15,
                    color: FastelPalette.muted,
                  ),
                  prefixIconConstraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  fillColor: FastelPalette.surfaceHigh,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: FastelPalette.stroke),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: FastelPalette.stroke),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: Color(0xFF555555)),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
            child: Text(
              'SÖHBƏTLƏR',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9.5,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w700,
                color: FastelPalette.muted,
              ),
            ),
          ),
          Expanded(
            child: conversations.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                    child: Text(
                      query.isEmpty
                          ? 'Hələ söhbət yoxdur. İlk mesajınızdan sonra burada görünəcək.'
                          : 'Axtarışa uyğun söhbət tapılmadı.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: FastelPalette.muted,
                        height: 1.4,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                    itemCount: conversations.length,
                    itemBuilder: (context, index) => _ConversationItem(
                      conversation: conversations[index],
                      selected: state.chat.currentConversationId ==
                          conversations[index].id,
                      onTap: () => state.openConversation(conversations[index]),
                      onDelete: () =>
                          state.chat.deleteConversation(conversations[index].id),
                    ),
                  ),
          ),
          const Divider(),
          // Compact bottom navigation
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
            child: Column(
              children: [
                for (var i = 1; i < HomeShell._destinations.length; i++)
                  _NavRow(
                    icon: HomeShell._destinations[i].icon,
                    label: HomeShell._destinations[i].label,
                    selected: state.tab == i,
                    onTap: () => state.selectTab(i),
                  ),
              ],
            ),
          ),
          // Device status line (desktop status strip, not a card)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 12, 10),
            child: Row(
              children: [
                const Icon(Icons.laptop_rounded, size: 13, color: FastelPalette.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${DeviceAdvisor.ramGb(device)} GB RAM · ${device.cpuCores} nüvə · '
                    '${DeviceAdvisor.storageGb(device)} GB boş',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: FastelPalette.muted,
                    ),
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

class _ToolbarRow extends StatelessWidget {
  const _ToolbarRow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FastelPalette.surfaceHigh,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: FastelPalette.stroke),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: FastelPalette.text),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.keyboard_arrow_right_rounded,
                size: 16,
                color: FastelPalette.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? FastelPalette.text : FastelPalette.muted;
    return Material(
      color: selected
          ? FastelPalette.primary.withValues(alpha: 0.08)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          height: 31,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 9),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConversationItem extends StatelessWidget {
  const _ConversationItem({
    required this.conversation,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final Conversation conversation;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  String _time(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: Material(
        color: selected
            ? FastelPalette.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 6, 2, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        conversation.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          color: selected ? FastelPalette.text : const Color(0xFFD0D0D0),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${conversation.modelName} · ${_time(conversation.updatedAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: FastelPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Söhbəti sil',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 13,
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
