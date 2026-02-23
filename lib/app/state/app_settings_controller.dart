import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class AppSettings {
  const AppSettings({required this.themeMode, required this.locale});

  final ThemeMode themeMode;
  final Locale locale;

  AppSettings copyWith({ThemeMode? themeMode, Locale? locale}) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      locale: locale ?? this.locale,
    );
  }
}

class AppSettingsController extends StateNotifier<AppSettings> {
  AppSettingsController(this._prefs)
    : super(
        AppSettings(
          themeMode: _readThemeMode(_prefs),
          locale: _readLocale(_prefs) ?? _fallbackLocale(),
        ),
      );

  final SharedPreferences _prefs;

  static const _themeKey = 'settings.themeMode';
  static const _localeKey = 'settings.locale';

  static ThemeMode _readThemeMode(SharedPreferences prefs) {
    final raw = prefs.getString(_themeKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static Locale? _readLocale(SharedPreferences prefs) {
    final raw = prefs.getString(_localeKey);
    if (raw == null || raw.isEmpty) return null;
    return Locale(raw);
  }

  static Locale _fallbackLocale() {
    final device = PlatformDispatcher.instance.locale;
    return (device.languageCode == 'fr')
        ? const Locale('fr')
        : const Locale('en');
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _prefs.setString(_themeKey, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  Future<void> setLocale(Locale locale) async {
    state = state.copyWith(locale: locale);
    await _prefs.setString(_localeKey, locale.languageCode);
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final appSettingsProvider =
    StateNotifierProvider<AppSettingsController, AppSettings>((ref) {
      final prefs = ref.watch(sharedPreferencesProvider);
      return AppSettingsController(prefs);
    });
