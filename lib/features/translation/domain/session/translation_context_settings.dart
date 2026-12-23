import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/language/book_languages.dart';
import '../../../../core/providers/settings_provider.dart';
import 'batch_sizing.dart';
import 'context_pruning.dart';

/// What a new translation session starts with: the first batch of a run,
/// and the first after the model changed.
enum SessionSeed {
  /// Only the rules and the glossary.
  none,

  /// The translation of the last few batches, so voice and names carry
  /// over.
  english,

  /// Source and translation of the last few batches: costs more, and shows
  /// how what the source leaves unsaid was read, such as who a sentence is
  /// about.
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

  /// The Max batch size setting: about how many tokens of translation one
  /// batch may take ([BatchSizing.batchTokenStops]). Untranslated batches
  /// are split again when it changes.
  final int maxBatchTokens;

  const TranslationContextSettings({
    this.longContext = true,
    this.contextLength = defaultContextLength,
    this.seed = SessionSeed.pairs,
    this.seedBatches = 6,
    this.maxBatchTokens = BatchSizing.defaultBatchTokens,
  });

  /// The answer tokens a batch gets: [maxBatchTokens], or less when the
  /// context length is too small for it.
  int get batchAnswerTokens =>
      BatchSizing.maxAnswerTokens(maxBatchTokens, contextLength);

  TranslationContextSettings copyWith({
    bool? longContext,
    int? contextLength,
    SessionSeed? seed,
    int? seedBatches,
    int? maxBatchTokens,
  }) => TranslationContextSettings(
    longContext: longContext ?? this.longContext,
    contextLength: contextLength ?? this.contextLength,
    seed: seed ?? this.seed,
    seedBatches: seedBatches ?? this.seedBatches,
    maxBatchTokens: maxBatchTokens ?? this.maxBatchTokens,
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
  static const _batchTokensKey = 'translation_max_batch_tokens';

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
      maxBatchTokens: _nearestBatchTokens(
        prefs.getInt(_batchTokensKey) ?? defaults.maxBatchTokens,
      ),
    );
  }

  Future<void> update(TranslationContextSettings settings) async {
    state = settings;
    await _prefs.setBool(_longContextKey, settings.longContext);
    await _prefs.setInt(_contextKey, settings.contextLength);
    await _prefs.setString(_seedKey, settings.seed.name);
    await _prefs.setInt(_seedBatchesKey, settings.seedBatches);
    await _prefs.setInt(_batchTokensKey, settings.maxBatchTokens);
  }

  static int _nearestBatchTokens(int value) => BatchSizing.batchTokenStops
      .reduce((a, b) => (a - value).abs() <= (b - value).abs() ? a : b);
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

/// How new batches of book [bookId] are measured: the Max batch size
/// setting within the context length, from the book's language (Japanese
/// while it is not known yet, as everywhere else) into [targetLanguage].
Future<BatchMeasure> batchMeasureForBook(
  AppDatabase db,
  String bookId, {
  required TranslationContextSettings settings,
  required String targetLanguage,
}) async => BatchMeasure(
  maxAnswerTokens: settings.batchAnswerTokens,
  languages: languagesOf(await db.booksDao.getBook(bookId), targetLanguage),
);
