import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import 'package:honyakuai/features/translation/domain/services/streaming_progress.dart';
import 'package:honyakuai/services/app_logger.dart';

import 'fake_ai_generator.dart';

part 'ai_service_completion.dart';
part 'ai_service_model_fetch.dart';
part 'ai_service_tool_call.dart';

enum AIProvider {
  openai,
  anthropic,
  venice,
  openrouter,
  grok,
  kobolcpp,
  fakeai,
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

/// Runs [body] with [progress] hearing every model request made inside it.
R withGenerationProgress<R>(GenerationProgress progress, R Function() body) =>
    runZoned(body, zoneValues: {generationProgressZoneKey: progress});

GenerationProgress? _zoneProgress() {
  final value = Zone.current[generationProgressZoneKey];
  return value is GenerationProgress ? value : null;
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
  }) : _backend = backend ?? _createBackend(provider, apiKey) {
    if (model.isEmpty) {
      throw ArgumentError('Model cannot be empty');
    }
  }

  static Future<List<String>> fetchModels(
    AIProvider provider,
    String apiKey,
  ) {
    return fetchModelsImpl(provider, apiKey);
  }

  /// The package backend that serves [provider], or null for `fakeai`.
  static mpa.ApiBackend? backendFor(AIProvider provider) {
    switch (provider) {
      case AIProvider.openai:
        return mpa.ApiBackend.openai;
      case AIProvider.anthropic:
        return mpa.ApiBackend.anthropic;
      case AIProvider.venice:
        return mpa.ApiBackend.venice;
      case AIProvider.openrouter:
        return mpa.ApiBackend.openrouter;
      case AIProvider.grok:
        return mpa.ApiBackend.grok;
      case AIProvider.kobolcpp:
        return mpa.ApiBackend.openaicompatible;
      case AIProvider.fakeai:
        return null;
    }
  }

  static String? _baseUrlFor(AIProvider provider) =>
      provider == AIProvider.kobolcpp ? kobolcppBaseUrl : null;

  static mpa.AiService? _createBackend(AIProvider provider, String apiKey) {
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
    );
  }

  bool get _requiresApiKey =>
      provider != AIProvider.kobolcpp && provider != AIProvider.fakeai;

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
