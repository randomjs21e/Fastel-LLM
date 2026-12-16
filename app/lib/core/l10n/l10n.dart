import 'package:flutter/widgets.dart';

import 'strings.dart';

/// Locale + strings for the whole app.
///
/// Deliberately tiny: one InheritedWidget, two `AppStrings` implementations.
class AppLocalizations extends InheritedWidget {
  const AppLocalizations({
    super.key,
    required this.strings,
    required this.locale,
    required super.child,
  });

  final AppStrings strings;
  final Locale locale;

  static AppStrings of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AppLocalizations>();
    assert(scope != null, 'AppLocalizations is missing above this widget');
    return scope!.strings;
  }

  static AppStrings read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppLocalizations>();
    return scope?.strings ?? const StringsAz();
  }

  @override
  bool updateShouldNotify(AppLocalizations oldWidget) =>
      locale != oldWidget.locale || strings.runtimeType != oldWidget.strings.runtimeType;
}

extension L10nContext on BuildContext {
  /// Shorthand used everywhere: `context.s.navChat`.
  AppStrings get s => AppLocalizations.of(this);

  Locale get appLocale => Localizations.localeOf(this);
}

AppStrings stringsFor(String code) =>
    code.startsWith('en') ? const StringsEn() : const StringsAz();

Locale localeFor(String code) =>
    code.startsWith('en') ? const Locale('en') : const Locale('az');
