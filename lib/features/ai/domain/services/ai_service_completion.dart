part of 'ai_service.dart';

extension AIServiceCompletion on AIService {
  Future<String> generateCompletion({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
    if (_backend == null) {
      _checkApiKey();
      _throwIfCancelled(cancelToken);
      final prompt = messages.isNotEmpty ? messages.last['content'] ?? '' : '';
      return FakeAIGenerator.generateFakeTranslation(prompt);
    }
    final buffer = StringBuffer();
    await for (final chunk in generateCompletionStream(
      messages: messages,
      maxTokens: maxTokens,
      temperature: temperature,
      cancelToken: cancelToken,
    )) {
      buffer.write(chunk);
    }
    return buffer.toString();
  }

  /// Streams the model's answer text. Thinking and usage chunks are dropped,
  /// though thinking is reported to [onProgress].
  Stream<String> generateCompletionStream({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
    GenerationProgress? onProgress,
  }) async* {
    _checkApiKey();
    final progress = onProgress ?? _zoneProgress();

    final backend = _backend;
    if (backend == null) {
      yield* _generateFakeAIStream(messages, cancelToken);
      return;
    }

    AppLogger().d('API STREAM CALL: ${provider.name} $model');
    progress?.call(GenerationPhase.waiting, 0, const {});
    var characters = 0;
    double? cost;
    final written = StringBuffer();
    // A JSON reply (models without tool calling) carries its pages the same
    // way the tool does; plain text counts nothing.
    final translated = TranslatedParagraphCounter();
    try {
      await for (final chunk in backend.generateTextStream(
        AIService._context(messages),
        model: model,
        temperature: temperature,
        maxTokens: maxTokens,
        cancelToken: cancelToken,
        type: 'translation',
      )) {
        cost = chunk.usageInfo?.cost ?? cost;
        if (chunk.type == mpa.ChunkType.thinking) {
          progress?.call(GenerationPhase.thinking, 0, translated.finished);
        } else if (chunk.type == mpa.ChunkType.text &&
            (chunk.textContent?.isNotEmpty ?? false)) {
          characters += chunk.textContent!.length;
          translated.add(chunk.textContent!);
          written.write(chunk.textContent!);
          progress?.call(
            GenerationPhase.writing,
            characters,
            translated.finished,
          );
          yield chunk.textContent!;
        }
      }
      _zoneCost()?.call(cost);
      _zoneWritten()?.call(countTextTokens(written.toString()));
    } on mpa.ToolFailure {
      _zoneCost()?.call(cost);
      rethrow;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        _zoneCost()?.call(null);
        rethrow;
      }
      throw await handleApiError(e, provider);
    }
  }

  Stream<String> _generateFakeAIStream(
    List<Map<String, String>> messages,
    CancelToken? cancelToken,
  ) async* {
    _throwIfCancelled(cancelToken);
    await FakeAIGenerator.simulateDelay();

    final prompt = messages.isNotEmpty ? messages.last['content'] ?? '' : '';
    final fullResponse = await FakeAIGenerator.generateFakeTranslation(prompt);

    final random = Random();
    var i = 0;
    while (i < fullResponse.length) {
      _throwIfCancelled(cancelToken);
      final end = min(i + 10 + random.nextInt(31), fullResponse.length);
      yield fullResponse.substring(i, end);
      i = end;
      await Future.delayed(Duration(milliseconds: 50 + random.nextInt(51)));
    }
  }
}

void _throwIfCancelled(CancelToken? cancelToken) {
  if (cancelToken?.isCancelled ?? false) {
    throw DioException(
      requestOptions: RequestOptions(path: ''),
      type: DioExceptionType.cancel,
    );
  }
}
