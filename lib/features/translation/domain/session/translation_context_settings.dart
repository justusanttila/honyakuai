import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/providers/settings_provider.dart';

/// What a new translation session starts with when the previous one ran
/// out of room or expired.
enum SessionSeed {
  /// Only the rules and the glossary.
  none,

  /// The English of the last few batches, so voice and names carry over.
  english,

  /// Source and English of the last few batches: costs more, helps most.
  pairs,
}

/// How batches share context.
class TranslationContextSettings {
  /// When true, batches of a book are translated in one growing
  /// conversation, so the model sees its own earlier translations and the
  /// provider can serve them from its prompt cache. When false, every batch
  /// is a separate request.
  final bool longContext;

  /// The session is restarted before its prompt would pass this many
  /// tokens.
  final int tokenBudget;

  final SessionSeed seed;

  /// How many earlier batches a restarted session is seeded with.
  final int seedBatches;

  const TranslationContextSettings({
    this.longContext = true,
    this.tokenBudget = 150000,
    this.seed = SessionSeed.english,
    this.seedBatches = 3,
  });

  TranslationContextSettings copyWith({
    bool? longContext,
    int? tokenBudget,
    SessionSeed? seed,
    int? seedBatches,
  }) => TranslationContextSettings(
    longContext: longContext ?? this.longContext,
    tokenBudget: tokenBudget ?? this.tokenBudget,
    seed: seed ?? this.seed,
    seedBatches: seedBatches ?? this.seedBatches,
  );
}

class TranslationContextSettingsNotifier
    extends StateNotifier<TranslationContextSettings> {
  TranslationContextSettingsNotifier(this._prefs) : super(_load(_prefs));

  final SharedPreferences _prefs;

  static const _longContextKey = 'translation_long_context';
  static const _budgetKey = 'translation_session_token_budget';
  static const _seedKey = 'translation_session_seed';
  static const _seedBatchesKey = 'translation_session_seed_batches';

  static TranslationContextSettings _load(SharedPreferences prefs) {
    const defaults = TranslationContextSettings();
    return TranslationContextSettings(
      longContext: prefs.getBool(_longContextKey) ?? defaults.longContext,
      tokenBudget: prefs.getInt(_budgetKey) ?? defaults.tokenBudget,
      seed: SessionSeed.values.firstWhere(
        (s) => s.name == prefs.getString(_seedKey),
        orElse: () => defaults.seed,
      ),
      seedBatches: prefs.getInt(_seedBatchesKey) ?? defaults.seedBatches,
    );
  }

  Future<void> update(TranslationContextSettings settings) async {
    state = settings;
    await _prefs.setBool(_longContextKey, settings.longContext);
    await _prefs.setInt(_budgetKey, settings.tokenBudget);
    await _prefs.setString(_seedKey, settings.seed.name);
    await _prefs.setInt(_seedBatchesKey, settings.seedBatches);
  }
}

final translationContextSettingsProvider =
    StateNotifierProvider<
      TranslationContextSettingsNotifier,
      TranslationContextSettings
    >(
      (ref) => TranslationContextSettingsNotifier(
        ref.watch(sharedPreferencesProvider),
      ),
    );
