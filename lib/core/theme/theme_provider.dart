import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'oursharecenter_theme_mode';
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  @override
  ThemeMode build() {
    _loadSavedTheme();
    return ThemeMode.dark; // ค่าเริ่มต้นเป็นโหมดมืด
  }

  Future<void> _loadSavedTheme() async {
    final saved = await _prefs.getString(_key);
    if (saved == null) return;
    final mode = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    state = mode;
  }

  Future<void> setTheme(ThemeMode mode) async {
    state = mode;
    await _prefs.setString(_key, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
