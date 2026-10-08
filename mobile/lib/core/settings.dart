import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device preferences: language and theme. Loaded before the first frame.
class AppSettings extends ChangeNotifier {
  static const locales = [Locale('en'), Locale('bn')];

  Locale locale = const Locale('en');
  ThemeMode themeMode = ThemeMode.system;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lang = prefs.getString('lang');
      if (lang != null && (lang == 'en' || lang == 'bn')) locale = Locale(lang);
      final theme = prefs.getString('theme');
      themeMode = ThemeMode.values.firstWhere((m) => m.name == theme, orElse: () => ThemeMode.system);
    } catch (_) {
      // Defaults are fine if storage is unavailable
    }
  }

  Future<void> setLanguage(String code) async {
    if (locale.languageCode == code) return;
    locale = Locale(code);
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('lang', code);
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('theme', mode.name);
    } catch (_) {}
  }
}
