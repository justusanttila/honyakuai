import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/presentation/app_theme.dart';
import '../../../core/providers/settings_provider.dart';

/// The bundled reading font.
const merriweather = 'Merriweather';

enum ReaderTheme { system, light, sepia, dark, black }

enum ReaderFont { merriweather, system }

/// How the reader looks. Saved for every book alike.
@immutable
class ReaderSettings {
  const ReaderSettings({
    this.fontSize = 18,
    this.lineHeight = 1.6,
    this.margin = 24,
    this.theme = ReaderTheme.system,
    this.font = ReaderFont.merriweather,
    this.justify = true,
    this.volumeKeys = true,
    this.volumeKeysSwapped = false,
  });

  static const minFontSize = 12.0;
  static const maxFontSize = 34.0;
  static const minMargin = 8.0;
  static const maxMargin = 96.0;

  final double fontSize;
  final double lineHeight;

  /// Space left and right of the text, in logical pixels.
  final double margin;
  final ReaderTheme theme;
  final ReaderFont font;
  final bool justify;

  /// Whether the volume buttons turn pages in the full view (Android).
  final bool volumeKeys;

  /// Volume up turns forward instead of volume down.
  final bool volumeKeysSwapped;

  ReaderSettings copyWith({
    double? fontSize,
    double? lineHeight,
    double? margin,
    ReaderTheme? theme,
    ReaderFont? font,
    bool? justify,
    bool? volumeKeys,
    bool? volumeKeysSwapped,
  }) => ReaderSettings(
    fontSize: (fontSize ?? this.fontSize).clamp(minFontSize, maxFontSize),
    lineHeight: (lineHeight ?? this.lineHeight).clamp(1.2, 2.2),
    margin: (margin ?? this.margin).clamp(minMargin, maxMargin),
    theme: theme ?? this.theme,
    font: font ?? this.font,
    justify: justify ?? this.justify,
    volumeKeys: volumeKeys ?? this.volumeKeys,
    volumeKeysSwapped: volumeKeysSwapped ?? this.volumeKeysSwapped,
  );

  Map<String, Object> toJson() => {
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'margin': margin,
    'theme': theme.name,
    'font': font.name,
    'justify': justify,
    'volumeKeys': volumeKeys,
    'volumeKeysSwapped': volumeKeysSwapped,
  };

  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    const d = ReaderSettings();
    T byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.firstWhere((v) => v.name == name, orElse: () => fallback);
    double number(Object? v, double fallback) =>
        v is num ? v.toDouble() : fallback;
    bool flag(Object? v, bool fallback) => v is bool ? v : fallback;
    return d.copyWith(
      fontSize: number(json['fontSize'], d.fontSize),
      lineHeight: number(json['lineHeight'], d.lineHeight),
      margin: number(json['margin'], d.margin),
      theme: byName(ReaderTheme.values, json['theme'], d.theme),
      font: byName(ReaderFont.values, json['font'], d.font),
      justify: flag(json['justify'], d.justify),
      volumeKeys: flag(json['volumeKeys'], d.volumeKeys),
      volumeKeysSwapped: flag(json['volumeKeysSwapped'], d.volumeKeysSwapped),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReaderSettings &&
      other.fontSize == fontSize &&
      other.lineHeight == lineHeight &&
      other.margin == margin &&
      other.theme == theme &&
      other.font == font &&
      other.justify == justify &&
      other.volumeKeys == volumeKeys &&
      other.volumeKeysSwapped == volumeKeysSwapped;

  @override
  int get hashCode => Object.hash(
    fontSize,
    lineHeight,
    margin,
    theme,
    font,
    justify,
    volumeKeys,
    volumeKeysSwapped,
  );
}

class ReaderSettingsNotifier extends StateNotifier<ReaderSettings> {
  ReaderSettingsNotifier(this._prefs) : super(_read(_prefs));

  static const key = 'reader_settings';
  final SharedPreferences _prefs;

  static ReaderSettings _read(SharedPreferences prefs) {
    final raw = prefs.getString(key);
    if (raw == null) return const ReaderSettings();
    try {
      return ReaderSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const ReaderSettings();
    }
  }

  void update(ReaderSettings Function(ReaderSettings s) change) {
    state = change(state);
    _prefs.setString(key, jsonEncode(state.toJson()));
  }
}

final readerSettingsProvider =
    StateNotifierProvider<ReaderSettingsNotifier, ReaderSettings>(
      (ref) => ReaderSettingsNotifier(ref.watch(sharedPreferencesProvider)),
    );

/// The colours of one reader theme.
@immutable
class ReaderColors {
  const ReaderColors({
    required this.background,
    required this.bar,
    required this.text,
    required this.muted,
    required this.flag,
    required this.selection,
    required this.match,
    required this.currentMatch,
    required this.spoken,
    required this.brightness,
  });

  final Color background;

  /// Behind the bars over the page: a shade off the page, so it is plain
  /// when they are shown.
  final Color bar;
  final Color text;
  final Color muted;

  /// Behind passages flagged for another look.
  final Color flag;

  /// Behind selected text. The app's own colour follows its theme, not the
  /// page's, and can vanish on the page.
  final Color selection;

  /// Behind the words a search found, and behind the ones it is at.
  final Color match;
  final Color currentMatch;

  /// Behind the words being read aloud: quiet, as it moves along while one
  /// reads with it.
  final Color spoken;
  final Brightness brightness;

  static final _panelThemes = <ReaderColors, ThemeData>{};

  /// The app's look in the page's colours, for a panel over the page.
  ThemeData get panelTheme => _panelThemes[this] ??=
      AppTheme.from(
        AppTheme.scheme(brightness).copyWith(
          surface: background,
          onSurface: text,
          onSurfaceVariant: muted,
          outlineVariant: muted.withValues(alpha: 0.35),
          primaryContainer: bar,
          onPrimaryContainer: text,
          surfaceContainerLow: Color.lerp(background, bar, 0.45),
          surfaceContainer: Color.lerp(background, bar, 0.7),
          surfaceContainerHigh: bar,
          surfaceContainerHighest: Color.lerp(bar, muted, 0.12),
        ),
      ).copyWith(
        textSelectionTheme: TextSelectionThemeData(
          selectionColor: selection,
          cursorColor: text,
          selectionHandleColor: muted,
        ),
      );

  /// The app's own look, for what is shown over the page and outside it.
  factory ReaderColors.ofApp(ThemeData theme) {
    final scheme = theme.colorScheme;
    final page = scheme.brightness == Brightness.dark ? dark : light;
    return ReaderColors(
      background: scheme.surface,
      bar: scheme.surfaceContainerHighest,
      text: scheme.onSurface,
      muted: scheme.onSurfaceVariant,
      flag: page.flag,
      selection: page.selection,
      match: page.match,
      currentMatch: page.currentMatch,
      spoken: page.spoken,
      brightness: scheme.brightness,
    );
  }

  static const light = ReaderColors(
    background: Color(0xFFFCFBF8),
    bar: Color(0xFFECE9E2),
    text: Color(0xFF1D1B18),
    muted: Color(0xFF77736C),
    flag: Color(0x33F5A623),
    selection: Color(0x664A90D9),
    match: Color(0xFFFFE69A),
    currentMatch: Color(0xFFFFB74D),
    spoken: Color(0x3D5BA66A),
    brightness: Brightness.light,
  );

  static const sepia = ReaderColors(
    background: Color(0xFFEBD9B4),
    bar: Color(0xFFDBC59A),
    text: Color(0xFF43301F),
    muted: Color(0xFF735B40),
    flag: Color(0x4DD9702B),
    selection: Color(0x66527FA8),
    match: Color(0xFFF7D368),
    currentMatch: Color(0xFFF0994A),
    spoken: Color(0x4D5E8F57),
    brightness: Brightness.light,
  );

  static const dark = ReaderColors(
    background: Color(0xFF141414),
    bar: Color(0xFF262626),
    text: Color(0xFFD6D3CD),
    muted: Color(0xFF8D8A85),
    flag: Color(0x40F5A623),
    selection: Color(0x805B8FC7),
    match: Color(0x59FFC107),
    currentMatch: Color(0xB3E65100),
    spoken: Color(0x4D6FBF7F),
    brightness: Brightness.dark,
  );

  /// Pure black, for OLED screens and reading in the dark.
  static const black = ReaderColors(
    background: Color(0xFF000000),
    bar: Color(0xFF1C1C1C),
    text: Color(0xFFC9C6C0),
    muted: Color(0xFF7D7A75),
    flag: Color(0x40F5A623),
    selection: Color(0x805B8FC7),
    match: Color(0x59FFC107),
    currentMatch: Color(0xB3E65100),
    spoken: Color(0x4D6FBF7F),
    brightness: Brightness.dark,
  );

  static ReaderColors of(ReaderTheme theme, Brightness appBrightness) =>
      switch (theme) {
        ReaderTheme.light => light,
        ReaderTheme.sepia => sepia,
        ReaderTheme.dark => dark,
        ReaderTheme.black => black,
        ReaderTheme.system => appBrightness == Brightness.dark ? dark : light,
      };
}
