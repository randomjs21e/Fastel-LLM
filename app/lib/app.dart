import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';

import 'core/app_state.dart';
import 'core/l10n/l10n.dart';
import 'core/theme/fastel_theme.dart';
import 'features/home/home_shell.dart';
import 'features/home/windows_shell.dart';
import 'features/setup/setup_screen.dart';

class FastelApp extends StatefulWidget {
  const FastelApp({super.key, required this.state});

  final AppState state;

  @override
  State<FastelApp> createState() => _FastelAppState();
}

class _FastelAppState extends State<FastelApp> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    // Desktop: when the window/app is asked to exit, stop the managed Fastel
    // Server child (tandem-server.exe) before the process goes away.
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await widget.state.shutdown();
        return AppExitResponse.exit;
      },
      onDetach: () {
        widget.state.server.stopSync();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    widget.state.server.stopSync();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final settings = state.settings;
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final locale = localeFor(settings.localeCode);
          final strings = stringsFor(settings.localeCode);
          return MaterialApp(
            title: 'Fastel LLM',
            debugShowCheckedModeBanner: false,
            locale: locale,
            supportedLocales: const [Locale('az'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildFastelTheme(Brightness.light),
            darkTheme: buildFastelTheme(Brightness.dark),
            themeMode: settings.themeMode,
            builder: (context, child) => AppLocalizations(
              strings: strings,
              locale: locale,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const _RootGate(),
          );
        },
      ),
    );
  }
}

/// Shows the first-run setup once, then the normal shell.
class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    if (!settings.onboarded) return const SetupScreen();
    return Platform.isWindows ? const WindowsShell() : const HomeShell();
  }
}
