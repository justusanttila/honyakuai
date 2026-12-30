import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import 'package:honyakuai/features/translation/domain/services/streaming_progress.dart';
import 'package:honyakuai/features/translation/domain/session/context_usage.dart';
import 'package:honyakuai/services/app_logger.dart';

import 'fake_ai_generator.dart';

part 'ai_service_completion.dart';
part 'ai_service_model_fetch.dart';
part 'ai_service_tool_call.dart';

/// Where model calls go: one of the package's backends, a custom
/// OpenAI-compatible server the user named, or the local `fakeai`.
class AIProvider {
  const AIProvider._(this.id, this.backend, {this.baseUrl, String? label})
    : _label = label;

  /// A built-in provider of the package.
  AIProvider.builtIn(mpa.ApiBackend backend)
    : this._(backend.name, backend, label: backend.displayName);

  /// A custom OpenAI-compatible provider, served at its own address.
  AIProvider.custom(mpa.CustomProvider custom)
    : this._(
        custom.id,
        mpa.ApiBackend.openaicompatible,
        baseUrl: custom.baseUrl,
        label: mpa.CustomProvider.displayName(custom),
      );

  static const openai = AIProvider._(
    'openai',
    mpa.ApiBackend.openai,
    label: 'OpenAI',
  );
  static const anthropic = AIProvider._(
    'anthropic',
    mpa.ApiBackend.anthropic,
    label: 'Anthropic',
  );
  static const venice = AIProvider._(
    'venice',
    mpa.ApiBackend.venice,
    label: 'Venice',
  );
  static const openrouter = AIProvider._(
    'openrouter',
    mpa.ApiBackend.openrouter,
    label: 'OpenRouter',
  );
  static const grok = AIProvider._('grok', mpa.ApiBackend.grok, label: 'Grok');

  /// KoboldCpp on this machine, as the app offered it before custom
  /// providers could be added.
  static const kobolcpp = AIProvider._(
    'kobolcpp',
    mpa.ApiBackend.openaicompatible,
    baseUrl: kobolcppBaseUrl,
    label: 'KoboldCpp',
  );

  /// Answers locally, without a network, for trying the app out.
  static const fakeai = AIProvider._(fakeaiId, null, label: 'Fake AI');

  static const fakeaiId = 'fakeai';

  /// The backend's name, the custom provider's id, or `fakeai`.
  final String id;

  /// The package backend that serves it; null for `fakeai`.
  final mpa.ApiBackend? backend;

  /// The server's address, for an OpenAI-compatible provider.
  final String? baseUrl;

  final String? _label;

  /// The provider's id, as sessions store it to tell whose context they
  /// hold and as error messages name it.
  String get name => id;

  /// The provider's name as the user sees it.
  String get label => _label ?? id;

  /// Whether calls need an API key. A local or self-hosted server often
  /// takes none, so custom providers send one only when it is given.
  bool get requiresApiKey =>
      backend != null && backend != mpa.ApiBackend.openaicompatible;

  @override
  bool operator ==(Object other) =>
      other is AIProvider &&
      other.id == id &&
      other.backend == backend &&
      other.baseUrl == baseUrl;

  @override
  int get hashCode => Object.hash(id, backend, baseUrl);

  @override
  String toString() => 'AIProvider($id)';
}

/// What a model request is doing, for the progress shown while it runs.
enum GenerationPhase {
  /// Sent; nothing has come back yet. Models that hide their reasoning
  /// (OpenAI's) stay here while they think.
  waiting,

  /// The model is reasoning before it answers.
  thinking,

  /// The answer (text or a tool call) is arriving.
  writing,
}

/// Hears what a request is doing: the [phase] and, while writing, how many
/// [characters] of the answer have arrived, and how many of those are
/// [translatedCharacters]: page text, not glossary entries, metadata or
/// prose around a tool call ([TranslatedTextCounter]).
typedef GenerationProgress =
    void Function(
      GenerationPhase phase,
      int characters,
      int translatedCharacters,
    );

/// Zone key under which a [GenerationProgress] can be set for every model
/// request made inside that zone, so the translation code does not have to
/// pass it through each layer.
const Symbol generationProgressZoneKey = #honyakuaiGenerationProgress;

/// Hears, after each model request, how many tokens of answer it wrote:
/// its text and tool calls, not its thinking ([countWrittenTokens]).
typedef GenerationWritten = void Function(int tokens);

/// Zone key for a [GenerationWritten], set beside the progress.
const Symbol generationWrittenZoneKey = #honyakuaiGenerationWritten;

/// Hears, after each model request that was answered, what the provider
/// charged for it in US dollars; null when it doesn't say, or when the
/// answer broke off before it could.
typedef GenerationCost = void Function(double? cost);

/// Zone key for a [GenerationCost], set beside the progress.
const Symbol generationCostZoneKey = #honyakuaiGenerationCost;

/// Runs [body] with [progress] hearing every model request made inside it,
/// [onWritten] what each finished request wrote and [onCost] what each cost.
R withGenerationProgress<R>(
  GenerationProgress progress,
  R Function() body, {
  GenerationWritten? onWritten,
  GenerationCost? onCost,
}) => runZoned(
  body,
  zoneValues: {
    generationProgressZoneKey: progress,
    generationWrittenZoneKey: ?onWritten,
    generationCostZoneKey: ?onCost,
  },
);

GenerationProgress? _zoneProgress() {
  final value = Zone.current[generationProgressZoneKey];
  return value is GenerationProgress ? value : null;
}

GenerationWritten? _zoneWritten() {
  final value = Zone.current[generationWrittenZoneKey];
  return value is GenerationWritten ? value : null;
}

GenerationCost? _zoneCost() {
  final value = Zone.current[generationCostZoneKey];
  return value is GenerationCost ? value : null;
}

/// KoboldCpp's OpenAI-compatible endpoint on the local machine.
const String kobolcppBaseUrl = 'http://localhost:5001/v1';

/// HonyakuAI's entry point for model calls.
///
/// Every real provider goes through the `multi_provider_ai` package, which
/// owns the HTTP protocols, streaming and tool calling. The `fakeai`
/// provider stays local so the app can be exercised without a network.
class AIService {
  final String apiKey;
  final AIProvider provider;
  final String model;

  /// The package service for [provider]; null for `fakeai`.
  final mpa.AiService? _backend;

  AIService({
    required this.apiKey,
    required this.provider,
    required this.model,
    mpa.AiService? backend,
    mpa.SamplingSettings sampling = mpa.SamplingSettings.none,
  }) : _backend = backend ?? _createBackend(provider, apiKey, sampling) {
    if (model.isEmpty) {
      throw ArgumentError('Model cannot be empty');
    }
  }

  static Future<List<String>> fetchModels(AIProvider provider, String apiKey) {
    return fetchModelsImpl(provider, apiKey);
  }

  /// The package backend that serves [provider], or null for `fakeai`.
  static mpa.ApiBackend? backendFor(AIProvider provider) => provider.backend;

  static String? _baseUrlFor(AIProvider provider) => provider.baseUrl;

  static mpa.AiService? _createBackend(
    AIProvider provider,
    String apiKey,
    mpa.SamplingSettings sampling,
  ) {
    final backend = backendFor(provider);
    if (backend == null) return null;
    return mpa.AiServiceFactory.createService(
      backend: backend,
      apiKey: apiKey,
      baseUrl: _baseUrlFor(provider),
      // Long chapter batches can take minutes to generate.
      receiveTimeout: const Duration(minutes: 10),
      openRouterAppName: 'HonyakuAI',
      openRouterSiteUrl: 'https://github.com/honyakuai',
      // Translation sessions and the editor chat resend a growing
      // conversation, so caching its prefix saves most of the input cost.
      promptCaching: true,
      // Only what the provider takes is sent.
      sampling: sampling,
    );
  }

  bool get _requiresApiKey => provider.requiresApiKey;

  void _checkApiKey() {
    if (apiKey.isEmpty && _requiresApiKey) {
      throw Exception('API key is required for ${provider.name} provider');
    }
  }

  static mpa.MessagesContext _context(List<Map<String, dynamic>> messages) {
    return mpa.MessagesContext([
      for (final message in messages)
        mpa.ChatMessage(
          role: (message['role'] ?? 'user').toString(),
          content: (message['content'] ?? '').toString(),
        ),
    ]);
  }
}
