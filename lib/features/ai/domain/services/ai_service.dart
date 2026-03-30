import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import 'package:honyakuai/services/app_logger.dart';
import 'package:honyakuai/services/http_client_service.dart';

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

class AIService {
  final String apiKey;
  final AIProvider provider;
  final String model;
  final HttpClientService _httpClient;

  AIService({
    required this.apiKey,
    required this.provider,
    required this.model,
    HttpClientService? httpClient,
  }) : _httpClient = httpClient ?? HttpClientService() {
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
}
