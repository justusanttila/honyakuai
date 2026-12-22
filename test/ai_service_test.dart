import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import 'helpers/requests.dart';

/// A package backend that answers from a script and records each request.
class ScriptedBackend
    implements
        mpa.AiService,
        mpa.ToolCapabilitiesProvider,
        mpa.StreamingToolTurns {
  ScriptedBackend({
    this.capabilities = mpa.ToolCapabilities.openAiCompatibleStreaming,
    this.textReply = '',
    this.toolTurn,
    this.error,
  });

  final mpa.ToolCapabilities capabilities;
  final String textReply;
  final mpa.ToolTurn? toolTurn;
  final Object? error;

  final List<List<mpa.ChatMessage>> textRequests = [];
  final List<
    ({List<mpa.ToolDefinition> tools, mpa.ToolChoice choice, bool streamed})
  >
  toolRequests = [];

  @override
  mpa.ToolCapabilities get toolCapabilities => capabilities;

  @override
  bool get supportsTools => capabilities.nonStreamingToolCalls;

  List<mpa.ChatMessage> _messages(mpa.AIContextResult context) =>
      switch (context) {
        mpa.MessagesContext(:final messages) => messages,
      };

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async* {
    textRequests.add(_messages(context));
    if (error != null) throw error!;
    yield mpa.StreamingChunk.thinking('hmm');
    for (var i = 0; i < textReply.length; i += 7) {
      yield mpa.StreamingChunk.text(
        textReply.substring(i, (i + 7).clamp(0, textReply.length)),
      );
    }
  }

  @override
  Future<String> generateText(
    mpa.AIContextResult context, {
    required String model,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async => textReply;

  @override
  Future<List<String>> fetchModels() async => const [];

  Future<mpa.ToolTurn> _tool(
    List<mpa.ToolDefinition> tools,
    mpa.ToolChoice choice,
    bool streamed,
  ) async {
    toolRequests.add((tools: tools, choice: choice, streamed: streamed));
    if (error != null) throw error!;
    return toolTurn ?? mpa.ToolTurn(text: 'no tool');
  }

  @override
  Future<mpa.ToolTurn> generateToolTurn(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => _tool(tools, const mpa.ToolChoice.auto(), false);

  @override
  Future<mpa.ToolTurn> generateToolTurnWithOptions(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    mpa.ToolChoice toolChoice = const mpa.ToolChoice.auto(),
    double temperature = 0.6,
    int maxTokens = 4096,
  }) => _tool(tools, toolChoice, false);

  @override
  Future<mpa.ToolTurn> generateToolTurnStreamWithOptions(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    required FutureOr<void> Function(String text) onText,
    FutureOr<void> Function(String text)? onThinking,
    FutureOr<void> Function()? onToolCallStarted,
    FutureOr<void> Function(int characters)? onToolArguments,
    FutureOr<void> Function(mpa.ToolArgumentsDelta delta)? onToolArgumentsDelta,
    CancelToken? cancelToken,
    mpa.ToolChoice toolChoice = const mpa.ToolChoice.auto(),
    double temperature = 0.6,
    int maxTokens = 4096,
  }) => _tool(tools, toolChoice, true);
}

AIService serviceWith(
  ScriptedBackend backend, {
  AIProvider provider = AIProvider.openai,
}) => AIService(
  apiKey: 'test-key',
  provider: provider,
  model: 'test-model',
  backend: backend,
);

mpa.ToolTurn callTurn(String name, Map<String, dynamic> args) => mpa.ToolTurn(
  toolCalls: [mpa.ToolCall(id: 'call-1', name: name, arguments: args)],
);

void main() {
  group('handleApiError', () {
    DioException failure({int? status, DioExceptionType? type}) => DioException(
      requestOptions: RequestOptions(path: '/chat'),
      type: type ?? DioExceptionType.badResponse,
      response: status == null
          ? null
          : Response(
              requestOptions: RequestOptions(path: '/chat'),
              statusCode: status,
            ),
    );

    test('dropped connections, timeouts and busy providers can wait', () async {
      for (final e in [
        failure(type: DioExceptionType.connectionError),
        failure(type: DioExceptionType.receiveTimeout),
        failure(status: 429),
        failure(status: 503),
      ]) {
        expect(
          await handleApiError(e, AIProvider.venice),
          isA<ProviderTemporaryError>(),
        );
      }
      final dropped = await handleApiError(
        failure(type: DioExceptionType.connectionError),
        AIProvider.venice,
      );
      expect('$dropped', 'Connection to venice failed. Check the connection.');
    });

    test('refused keys and an empty account stop the run', () async {
      for (final status in [401, 402, 403]) {
        expect(
          await handleApiError(failure(status: status), AIProvider.venice),
          isA<ProviderFatalError>(),
        );
      }
      final noCredit = DioException(
        requestOptions: RequestOptions(path: '/chat'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/chat'),
          statusCode: 400,
          data: {
            'error': {
              'message': 'Your credit balance is too low to access the API.',
            },
          },
        ),
      );
      expect(
        await handleApiError(noCredit, AIProvider.anthropic),
        isA<ProviderFatalError>(),
      );
    });

    test('a prompt too long for the model is told apart', () async {
      final tooLong = DioException(
        requestOptions: RequestOptions(path: '/chat'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/chat'),
          statusCode: 400,
          data: {
            'error': {
              'message':
                  "This model's maximum context length is 131072 tokens.",
            },
          },
        ),
      );
      expect(
        await handleApiError(tooLong, AIProvider.openai),
        isA<ProviderContextTooLongError>(),
      );
    });

    test('refused keys and bad requests do not', () async {
      for (final status in [400, 401, 404]) {
        expect(
          await handleApiError(failure(status: status), AIProvider.venice),
          isNot(isA<ProviderTemporaryError>()),
        );
      }
    });
  });

  group('AIService over multi_provider_ai', () {
    test('generateCompletion joins streamed text and drops thinking', () async {
      final backend = ScriptedBackend(textReply: 'Hello world, again.');
      final result = await serviceWith(backend).generateCompletion(
        messages: [
          {'role': 'system', 'content': 'Be brief.'},
          {'role': 'user', 'content': 'Hello'},
        ],
        maxTokens: 100,
      );

      expect(result, 'Hello world, again.');
      final sent = backend.textRequests.single;
      expect(sent.map((m) => m.role), ['system', 'user']);
      expect(sent.last.content, 'Hello');
    });

    test('generateCompletion maps provider errors to readable messages', () {
      final backend = ScriptedBackend(
        error: DioException(
          requestOptions: RequestOptions(path: '/chat/completions'),
          response: Response(
            statusCode: 429,
            requestOptions: RequestOptions(path: ''),
          ),
        ),
      );
      expect(
        () => serviceWith(backend).generateCompletion(
          messages: [
            {'role': 'user', 'content': 'Hello'},
          ],
          maxTokens: 100,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Rate limit exceeded'),
          ),
        ),
      );
    });

    test('a rejected streamed request shows the provider\'s reason', () {
      // Streamed requests keep the error body as a stream; a 400 used to
      // read as an API key problem whatever the provider said.
      final body = utf8.encode(
        jsonEncode({
          'type': 'error',
          'error': {
            'type': 'invalid_request_error',
            'message': 'max_tokens: 64000 > 32000, the maximum for this model',
          },
        }),
      );
      final backend = ScriptedBackend(
        error: DioException(
          requestOptions: RequestOptions(path: '/messages'),
          response: Response(
            statusCode: 400,
            data: ResponseBody(Stream.value(Uint8List.fromList(body)), 400),
            requestOptions: RequestOptions(path: ''),
          ),
        ),
      );
      expect(
        () => serviceWith(backend).generateCompletion(
          messages: [
            {'role': 'user', 'content': 'Hello'},
          ],
          maxTokens: 100,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            allOf(
              contains('HTTP 400'),
              contains('the maximum for this model'),
              isNot(contains('API key')),
            ),
          ),
        ),
      );
    });

    test('generateCompletion requires an API key for hosted providers', () {
      final service = AIService(
        apiKey: '',
        provider: AIProvider.openai,
        model: 'gpt-4',
        backend: ScriptedBackend(),
      );
      expect(
        () => service.generateCompletion(
          messages: [
            {'role': 'user', 'content': 'Hello'},
          ],
          maxTokens: 100,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('API key is required'),
          ),
        ),
      );
    });

    test(
      'generateWithToolCall forces the named tool and streams the turn',
      () async {
        final backend = ScriptedBackend(
          toolTurn: callTurn('submit_x', {'value': 'ok'}),
        );
        final args = await serviceWith(backend).generateWithToolCall(
          messages: [
            {'role': 'user', 'content': 'Go'},
          ],
          toolName: 'submit_x',
          toolDescription: 'Submit x.',
          inputSchema: {
            'type': 'object',
            'properties': {
              'value': {'type': 'string'},
            },
          },
          maxTokens: 100,
        );

        expect(args, {'value': 'ok'});
        final request = backend.toolRequests.single;
        expect(request.streamed, isTrue);
        expect(request.tools.single.name, 'submit_x');
        expect(request.choice, isA<mpa.ToolChoiceNamed>());
      },
    );

    test(
      'generateWithToolCall offers the tool when it cannot be forced',
      () async {
        final backend = ScriptedBackend(
          capabilities: const mpa.ToolCapabilities(nonStreamingToolCalls: true),
          toolTurn: callTurn('submit_x', {'value': 'ok'}),
        );
        await serviceWith(backend).generateWithToolCall(
          messages: [
            {'role': 'user', 'content': 'Go'},
          ],
          toolName: 'submit_x',
          toolDescription: 'Submit x.',
          inputSchema: {'type': 'object'},
          maxTokens: 100,
        );

        final request = backend.toolRequests.single;
        expect(request.streamed, isFalse);
        expect(request.choice, isA<mpa.ToolChoiceAuto>());
      },
    );

    test('generateWithToolCall reports a text answer as ToolNotCalled', () {
      final backend = ScriptedBackend(toolTurn: mpa.ToolTurn(text: 'Sorry'));
      expect(
        () => serviceWith(backend).generateWithToolCall(
          messages: [
            {'role': 'user', 'content': 'Go'},
          ],
          toolName: 'submit_x',
          toolDescription: 'Submit x.',
          inputSchema: {'type': 'object'},
          maxTokens: 100,
        ),
        throwsA(isA<ToolNotCalledException>()),
      );
    });

    test('supportsToolCalls follows the backend capabilities', () {
      expect(serviceWith(ScriptedBackend()).supportsToolCalls, isTrue);
      expect(
        serviceWith(
          ScriptedBackend(capabilities: mpa.ToolCapabilities.none),
        ).supportsToolCalls,
        isFalse,
      );
    });

    test('providers map to package backends', () {
      expect(
        AIService.backendFor(AIProvider.anthropic),
        mpa.ApiBackend.anthropic,
      );
      expect(
        AIService.backendFor(AIProvider.kobolcpp),
        mpa.ApiBackend.openaicompatible,
      );
      expect(AIService.backendFor(AIProvider.fakeai), isNull);
    });

    test('fetchModels throws for empty API key for OpenAI', () {
      expect(
        () => AIService.fetchModels(AIProvider.openai, ''),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('API key is required'),
          ),
        ),
      );
    });

    test('fetchModels returns fake model list for fakeai', () async {
      final models = await AIService.fetchModels(AIProvider.fakeai, '');
      expect(models, ['fakeai-fast', 'fakeai-quality', 'fakeai-creative']);
    });

    test('fakeai generates JSON locally and has no tool support', () async {
      final fake = AIService(
        apiKey: '',
        provider: AIProvider.fakeai,
        model: 'fakeai-fast',
      );
      expect(fake.supportsToolCalls, isFalse);

      final result = await fake.generateCompletion(
        messages: [
          {'role': 'user', 'content': 'translate 2 pages of content'},
        ],
        maxTokens: 100,
      );
      final json = jsonDecode(result);
      expect((json['pages'] as Map).keys, containsAll(['p0', 'p1']));
    });
  });

  group('TranslationEngine tool use', () {
    test('translates a batch through submit_translation', () async {
      final backend = ScriptedBackend(
        toolTurn: callTurn('submit_translation', {
          'pages': {'p0': 'Hello.', 'p1': '"Goodbye."'},
          'glossary_entries': [
            {'term': '東城・刃更', 'preferred_en': 'Toujou Basara', 'notes': 'male'},
          ],
        }),
      );

      final result = await TranslationEngine.translateRequest(
        aiService: serviceWith(backend),
        request: requestOf([
          ['こんにちは。'],
          ['「さようなら。」'],
        ]),
        glossary: const [],
      );

      final request = backend.toolRequests.single;
      expect(request.tools.single.name, 'submit_translation');
      expect(backend.textRequests, isEmpty);
      expect(
        [for (final p in result.translated) p.translation],
        ['Hello.', '"Goodbye."'],
      );
      expect(result.glossaryEntries.single.preferredEnglish, 'Toujou Basara');
      expect(result.untranslated, isEmpty);
      expect(result.outputTokens, greaterThan(0));
    });

    test('falls back to JSON text when the model skips the tool', () async {
      final backend = ScriptedBackend(
        toolTurn: mpa.ToolTurn(text: 'I cannot use tools.'),
        textReply: jsonEncode({'content': 'Hello.', 'glossary_entries': []}),
      );

      final result = await TranslationEngine.translateRequest(
        aiService: serviceWith(backend),
        request: requestOf([
          ['こんにちは。'],
        ]),
        glossary: const <GlossaryEntry>[],
      );

      expect(backend.toolRequests, hasLength(1));
      expect(
        backend.textRequests.single.last.content,
        contains('Return ONLY valid JSON'),
      );
      expect([for (final p in result.translated) p.translation], ['Hello.']);
    });

    test('a cancelled tool call is not retried as text', () {
      final backend = ScriptedBackend(
        error: DioException(
          requestOptions: RequestOptions(path: ''),
          type: DioExceptionType.cancel,
        ),
      );
      expect(
        () => TranslationEngine.translateRequest(
          aiService: serviceWith(backend),
          request: requestOf([
            ['こんにちは。'],
          ]),
          glossary: const [],
        ),
        throwsA(isA<DioException>()),
      );
    });

    test('translates metadata through submit_metadata', () async {
      final backend = ScriptedBackend(
        toolTurn: callTurn('submit_metadata', {
          'title': 'The Testament',
          'author': 'Uesu Tetsuto',
          'chapters': ['Prologue', 'Chapter One'],
        }),
      );

      final result = await TranslationEngine.translateMetadata(
        aiService: serviceWith(backend),
        originalTitle: '新妹魔王の契約者',
        originalAuthor: '上栖綴人',
        chapterTitles: ['プロローグ', '第一章'],
      );

      expect(backend.toolRequests.single.tools.single.name, 'submit_metadata');
      expect(result.title, 'The Testament');
      expect(result.chapterTitles, ['Prologue', 'Chapter One']);
      expect(result.missingChapterTitles, 0);
    });

    test(
      'metadata left out or left in Japanese counts as not translated',
      () async {
        // A cut-off answer: fewer titles than asked for.
        final short = await TranslationEngine.translateMetadata(
          aiService: serviceWith(
            ScriptedBackend(
              toolTurn: callTurn('submit_metadata', {
                'title': 'The Testament',
                'author': 'Uesu Tetsuto',
                'chapters': ['Prologue'],
              }),
            ),
          ),
          originalTitle: '新妹魔王の契約者',
          originalAuthor: '上栖綴人',
          chapterTitles: ['プロローグ', '第一章'],
        );
        expect(short.chapterTitles, [null, null]);

        // Empty arguments, or the Japanese handed back.
        final echoed = await TranslationEngine.translateMetadata(
          aiService: serviceWith(
            ScriptedBackend(
              toolTurn: callTurn('submit_metadata', {
                'title': '新妹魔王の契約者',
                'chapters': ['Prologue', '第一章'],
              }),
            ),
          ),
          originalTitle: '新妹魔王の契約者',
          originalAuthor: '上栖綴人',
          chapterTitles: ['プロローグ', '第一章'],
        );
        expect(echoed.title, isNull);
        expect(echoed.author, isNull);
        expect(echoed.chapterTitles, ['Prologue', null]);
      },
    );

    test('an unusable text answer for metadata is an error', () {
      final backend = ScriptedBackend(
        toolTurn: mpa.ToolTurn(text: 'Sorry.'),
        textReply: 'Sorry, I cannot.',
      );
      expect(
        () => TranslationEngine.translateMetadata(
          aiService: serviceWith(backend),
          originalTitle: '新妹魔王の契約者',
          originalAuthor: '上栖綴人',
          chapterTitles: ['プロローグ'],
        ),
        throwsA(isA<MetadataTranslationException>()),
      );
    });
  });
}
