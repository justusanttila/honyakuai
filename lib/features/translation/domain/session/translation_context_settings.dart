import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/providers/settings_provider.dart';
import 'context_pruning.dart';

/// What a new translation session starts with: the first batch after the
/// model changed, the session was reset, or work resumed on a book.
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

  /// The most tokens one request may use, prompt and answer together.
  /// Set it to the model's context window or lower. A conversation that
  /// would pass it drops its oldest batches; see [ContextPruner].
  final int contextLength;

  final SessionSeed seed;

  /// How many earlier batches a new session is seeded with.
  final int seedBatches;

  const TranslationContextSettings({
    this.longContext = true,
    this.contextLength = defaultContextLength,
    this.seed = SessionSeed.english,
    this.seedBatches = 3,
  });

  TranslationContextSettings copyWith({
    bool? longContext,
    int? contextLength,
    SessionSeed? seed,
    int? seedBatches,
  }) => TranslationContextSettings(
    longContext: longContext ?? this.longContext,
    contextLength: contextLength ?? this.contextLength,
    seed: seed ?? this.seed,
    seedBatches: seedBatches ?? this.seedBatches,
  );
}

class TranslationContextSettingsNotifier
    extends StateNotifier<TranslationContextSettings> {
  TranslationContextSettingsNotifier(this._prefs) : super(_load(_prefs));

  final SharedPreferences _prefs;

  static const _longContextKey = 'translation_long_context';
  static const _contextKey = 'translation_context_length';

  /// The setting this replaced: the size at which a session restarted.
  static const _legacyBudgetKey = 'translation_session_token_budget';
  static const _seedKey = 'translation_session_seed';
  static const _seedBatchesKey = 'translation_session_seed_batches';

  static TranslationContextSettings _load(SharedPreferences prefs) {
    const defaults = TranslationContextSettings();
    return TranslationContextSettings(
      longContext: prefs.getBool(_longContextKey) ?? defaults.longContext,
      contextLength: nearestContextLength(
        prefs.getInt(_contextKey) ??
            prefs.getInt(_legacyBudgetKey) ??
            defaults.contextLength,
      ),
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
    await _prefs.setInt(_contextKey, settings.contextLength);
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
