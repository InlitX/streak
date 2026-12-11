import 'dart:ui';

import 'package:streak/l10n/app_localizations.dart';

const shippedLanguages = {
  'ar', 'ca', 'de', 'en', 'es', 'fr', 'ko', 'pt', 'pt_BR', 'ro', 'ru', 'tr', 'uk', 'zh',
};

List<Locale> get shippedLocales => AppLocalizations.supportedLocales
    .where((l) => shippedLanguages.contains(l.toString()))
    .toList();

Locale pickLocale(Iterable<Locale>? wanted) {
  for (final locale in wanted ?? const <Locale>[]) {
    final regional = Locale(locale.languageCode, locale.countryCode);
    if (shippedLanguages.contains(regional.toString())) {
      return regional;
    }
    if (shippedLanguages.contains(locale.languageCode)) {
      return Locale(locale.languageCode);
    }
  }
  return const Locale('en');
}
