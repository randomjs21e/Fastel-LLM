import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/downloads.dart';
import '../../core/device_advisor.dart';
import '../../core/engagement.dart';
import '../../core/platform/window_bridge.dart';
import '../../core/theme/palette.dart';
import '../benchmarks/benchmark_screen.dart';
import '../catalog/catalog_screen.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_screen.dart';
import '../tools/tools_screen.dart';
import '../widgets/fastel_logo.dart';
import '../widgets/model_picker.dart';
import 'home_shell.dart';

/// Dedicated Ollama / Windows 11-style shell for desktop.
///
/// - Custom in-app title bar (window drag, minimize/maximize/close via Win32
///   MethodChannel, inline model status pill instead of Android top banners).
/// - Persistent collapsible left sidebar (Chat, Models, Agent, Benchmark, Tools,
///   Settings + conversation history).
/// - No bottom DownloadBanner and no Material SnackBars (compact title-bar
///   download indicator and desktop overlay toasts are used instead).
/// - Android/mobile keeps `HomeShell` unchanged.
class WindowsShell extends StatelessWidget {
  const WindowsShell({super.key});

  static const _navItems = [
    (
      icon: Icons.chat_bubble_outline_rounded,
      active: Icons.chat_bubble_rounded,
      label: 'Söhbət',
      tab: 0,
    ),
    (
      icon: Icons.memory_outlined,
      active: Icons.memory_rounded,
      label: 'Modellər',
      tab: 1,
    ),
    (
      icon: Icons.auto_awesome_outlined,
      active: Icons.auto_awesome_rounded,
      label: 'Agent',
      tab: -1,
    ),
    (
      icon: Icons.handyman_outlined,
      active: Icons.handyman_rounded,
      label: 'Alətlər',
      tab: 4,
    ),
    (
      icon: Icons.speed_outlined,
      active: Icons.speed_rounded,
      label: 'Benchmark',
      tab: 2,
    ),
    (
      icon: Icons.tune_rounded,
      active: Icons.tune_rounded,
      label: 'Ayarlar',
      tab: 3,
    ),
  ];

  List<Widget> _screens(int tab) => [
    const ChatScreen(embedded: true),
    ModelsScreen(visible: tab == 1),
    const BenchmarkScreen(),
    const SettingsScreen(),
    const ToolsScreen(),
  ];

  void _openNav(AppState state, int navTab) {
    if (navTab == -1) {
      state.setAgentMode(true);
      state.selectTab(0);
    } else {
      if (navTab == 0) state.setAgentMode(false);
      state.selectTab(navTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 780;
    final screens = _screens(state.tab);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            state.startNewChat,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: context.bg,
          body: Column(
            children: [
              _TitleBar(state: state, width: width, wide: wide),
              Expanded(
                child: wide
                    ? Row(
                        children: [
                          if (state.sidebarOpen)
                            _DesktopSidebar(
                              state: state,
                              onOpenNav: (t) => _openNav(state, t),
                            )
                          else
                            _CollapsedRail(
                              state: state,
                              onOpenNav: (t) => _openNav(state, t),
                            ),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: context.line,
                          ),
                          Expanded(
                            child: IndexedStack(
                              index: state.tab,
                              children: screens,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: IndexedStack(
                              index: state.tab,
                              children: screens,
                            ),
                          ),
                          NavigationBar(
                            selectedIndex: state.tab,
                            onDestinationSelected: (i) {
                              state.setAgentMode(false);
                              state.selectTab(i);
                            },
                            destinations: const [
                              NavigationDestination(
                                icon: Icon(Icons.chat_bubble_outline_rounded),
                                label: 'Söhbət',
                              ),
                              NavigationDestination(
                                icon: Icon(Icons.memory_outlined),
                                label: 'Modellər',
                              ),
                              NavigationDestination(
                                icon: Icon(Icons.speed_outlined),
                                label: 'Benchmark',
                              ),
                              NavigationDestination(
                                icon: Icon(Icons.tune_rounded),
                                label: 'Ayarlar',
                              ),
                              NavigationDestination(
                                icon: Icon(Icons.handyman_outlined),
                                label: 'Alətlər',
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({
    required this.state,
    required this.width,
    required this.wide,
  });

  final AppState state;
  final double width;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final chat = state.chat;
    final downloadTask = state.downloads.active;
    final showDownload =
        downloadTask != null &&
        downloadTask.state == DownloadState.running &&
        width >= 1120;

    Widget dragArea() => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => WindowBridge.drag(),
      onDoubleTap: () => WindowBridge.toggleMaximize(),
      child: const SizedBox.expand(),
    );

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: context.panel,
        border: Border(bottom: BorderSide(color: context.line)),
      ),
      child: Row(
        children: [
          if (wide)
            SizedBox(
              width: 38,
              child: IconButton(
                tooltip: state.sidebarOpen ? 'Sidebar-ı bağla' : 'Sidebar-ı aç',
                onPressed: state.toggleSidebar,
                icon: Icon(
                  Icons.view_sidebar_outlined,
                  size: 17,
                  color: context.sub,
                ),
              ),
            )
          else
            const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => WindowBridge.drag(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const FastelLogo(size: 20),
                if (width >= 520) ...[
                  const SizedBox(width: 7),
                  Text(
                    'Fastel LLM',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.fg,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (width >= 880) ...[
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.min(360, width * 0.32),
              ),
              child: _ModelStatusPill(state: state),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: dragArea()),
          if (showDownload) ...[
            _TitleDownloadChip(task: downloadTask, state: state),
            const SizedBox(width: 8),
          ] else if (!chat.isLoaded && width < 880) ...[
            const SizedBox.shrink(),
          ],
          const _WindowCaptionButtons(),
        ],
      ),
    );
  }
}

class _ModelStatusPill extends StatelessWidget {
  const _ModelStatusPill({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final chat = state.chat;
    final loading = chat.isLoading || state.serverLoading;
    final loaded = chat.isLoaded;
    final label = state.serverLoading
        ? 'Fastel Server yüklənir… (${state.serverModelKey})'
        : loading
        ? 'Model yüklənir...'
        : loaded
        ? state.activeModelLabel
        : 'Model seçin';
    final color = loading
        ? FastelPalette.accent
        : loaded
        ? FastelPalette.success
        : context.sub;

    return Tooltip(
      message: 'Modeli dəyiş (lokal · offline)',
      child: Material(
        color: context.fill,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: () => showModelPicker(context),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: context.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.6),
                  )
                else
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.fg,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.unfold_more_rounded, size: 13, color: context.sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleDownloadChip extends StatelessWidget {
  const _TitleDownloadChip({required this.task, required this.state});

  final DownloadTask task;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: context.fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.downloading_rounded,
            size: 13,
            color: FastelPalette.accent,
          ),
          const SizedBox(width: 5),
          Text(
            'Yüklənir ${(task.progress * 100).round()}%',
            style: TextStyle(fontSize: 10.5, color: context.fg),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: state.downloads.cancel,
            child: Icon(Icons.close_rounded, size: 12, color: context.sub),
          ),
        ],
      ),
    );
  }
}

class _WindowCaptionButtons extends StatefulWidget {
  const _WindowCaptionButtons();

  @override
  State<_WindowCaptionButtons> createState() => _WindowCaptionButtonsState();
}

class _WindowCaptionButtonsState extends State<_WindowCaptionButtons> {
  bool _maximized = false;

  Future<void> _toggleMaximize() async {
    final max = await WindowBridge.toggleMaximize();
    if (mounted) setState(() => _maximized = max);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CaptionButton(
          icon: Icons.remove_rounded,
          tooltip: 'Kiçilt',
          onTap: WindowBridge.minimize,
        ),
        _CaptionButton(
          icon: _maximized
              ? Icons.filter_none_rounded
              : Icons.crop_square_rounded,
          tooltip: _maximized ? 'Bərpa et' : 'Böyüt',
          onTap: _toggleMaximize,
          iconSize: _maximized ? 13 : 14,
        ),
        _CaptionButton(
          icon: Icons.close_rounded,
          tooltip: 'Bağla',
          hoverColor: FastelPalette.danger,
          onTap: () async {
            // Stop the managed Fastel Server child before closing the window.
            await AppScope.read(context).shutdown();
            await WindowBridge.close();
          },
        ),
      ],
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.hoverColor,
    this.iconSize = 16,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? hoverColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final accent = hoverColor;
    return SizedBox(
      width: 46,
      height: 41,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            hoverColor: accent?.withValues(alpha: 0.85) ?? context.fill,
            child: Icon(icon, size: iconSize, color: context.fg),
          ),
        ),
      ),
    );
  }
}

class _CollapsedRail extends StatelessWidget {
  const _CollapsedRail({required this.state, required this.onOpenNav});

  final AppState state;
  final ValueChanged<int> onOpenNav;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      color: context.panel,
      child: Column(
        children: [
          const SizedBox(height: 10),
          IconButton(
            tooltip: 'Yeni söhbət',
            onPressed: state.startNewChat,
            icon: Icon(Icons.add_rounded, size: 19, color: context.fg),
          ),
          const SizedBox(height: 6),
          for (final item in WindowsShell._navItems)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: IconButton(
                tooltip: item.label,
                onPressed: () => onOpenNav(item.tab),
                icon: Icon(
                  item.tab == -1
                      ? (state.agentMode && state.tab == 0
                            ? item.active
                            : item.icon)
                      : (state.tab == item.tab &&
                                (item.tab != 0 || !state.agentMode)
                            ? item.active
                            : item.icon),
                  size: 19,
                  color: context.fg,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DesktopSidebar extends StatefulWidget {
  const _DesktopSidebar({required this.state, required this.onOpenNav});

  final AppState state;
  final ValueChanged<int> onOpenNav;

  @override
  State<_DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<_DesktopSidebar> {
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
    final query = _search.text.trim().toLowerCase();
    final all = state.chat.conversations.conversations;
    final conversations = query.isEmpty
        ? all
        : all
              .where(
                (c) =>
                    c.title.toLowerCase().contains(query) ||
                    c.modelName.toLowerCase().contains(query),
              )
              .toList(growable: false);

    return Container(
      width: 248,
      color: context.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            child: Material(
              color: context.fill,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  state.setAgentMode(false);
                  state.startNewChat();
                },
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.line),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.add_rounded, size: 17, color: context.fg),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Yeni söhbət',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.fg,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Ctrl+N',
                        style: TextStyle(fontSize: 10, color: context.sub),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Column(
              children: [
                for (final item in WindowsShell._navItems)
                  _SideNavRow(
                    icon: item.tab == -1
                        ? (state.agentMode && state.tab == 0
                              ? item.active
                              : item.icon)
                        : (state.tab == item.tab &&
                                  (item.tab != 0 || !state.agentMode)
                              ? item.active
                              : item.icon),
                    label: item.tab == -1 ? 'Agent (fayl / alət)' : item.label,
                    selected: item.tab == -1
                        ? (state.agentMode && state.tab == 0)
                        : (state.tab == item.tab &&
                              (item.tab != 0 || !state.agentMode)),
                    onTap: () => widget.onOpenNav(item.tab),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
            child: SizedBox(
              height: 30,
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Söhbətlərdə axtar...',
                  hintStyle: TextStyle(fontSize: 11.5, color: context.sub),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 14,
                    color: context.sub,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  fillColor: context.fill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: context.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: context.line),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: Text(
              'SÖHBƏTLƏR',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9.5,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w700,
                color: context.sub,
              ),
            ),
          ),
          Expanded(
            child: conversations.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                    child: Text(
                      query.isEmpty
                          ? 'Hələ söhbət yoxdur.'
                          : 'Axtarışa uyğun söhbət yoxdur.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.sub,
                        height: 1.4,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                    itemCount: conversations.length,
                    itemBuilder: (context, index) => ConversationListItem(
                      conversation: conversations[index],
                      selected:
                          state.chat.currentConversationId ==
                          conversations[index].id,
                      onTap: () => state.openConversation(conversations[index]),
                    ),
                  ),
          ),
          Divider(height: 1, color: context.line),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Icon(Icons.laptop_rounded, size: 13, color: context.sub),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${DeviceAdvisor.ramGb(state.device)} GB RAM · '
                    '${state.device.cpuCores} nüvə · 🔥 ${state.settings.streakDays} gün · '
                    '⭐ Sv.${Engagement.levelForXp(state.settings.xp)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: context.sub),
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

class _SideNavRow extends StatelessWidget {
  const _SideNavRow({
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
    final color = selected ? context.fg : context.sub;
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: Material(
        color: selected
            ? context.fg.withValues(alpha: 0.07)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: color,
                    ),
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
