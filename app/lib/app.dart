import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'core/app_state.dart';
import 'core/l10n/l10n.dart';
import 'core/theme/fastel_theme.dart';
import 'features/home/home_shell.dart';
import 'features/setup/setup_screen.dart';

class FastelApp extends StatelessWidget {
  const FastelApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final settings = state.settings;
    final locale = localeFor(settings.localeCode);
    final strings = stringsFor(settings.localeCode);

    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'Fastel LLM',
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: const [Locale('az'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: buildFastelTheme(Brightness.dark),
        darkTheme: buildFastelTheme(Brightness.dark),
        themeMode: ThemeMode.dark,
        builder: (context, child) => AppLocalizations(
          strings: strings,
          locale: locale,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const _RootGate(),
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
    return settings.onboarded ? const HomeShell() : const SetupScreen();
  }
}
