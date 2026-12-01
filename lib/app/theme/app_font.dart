class AppFont {
  const AppFont._();

  static bool system = false;

  static String? of(String family) => system ? null : family;
}
