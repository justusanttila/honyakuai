import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/services/http_client_service.dart';

// Generate mocks
@GenerateMocks([HttpClientService])
import 'ai_service_test.mocks.dart';

void main() {
  group('AIService Tests', () {
    late AIService aiService;
    late MockHttpClientService mockHttpClient;

    setUp(() {
      mockHttpClient = MockHttpClientService();
      aiService = AIService(
        apiKey: 'test-key',
        provider: AIProvider.openai,
        model: 'gpt-4',
        httpClient: mockHttpClient,
      );
    });

    test('generateCompletion makes correct API call for OpenAI', () async {
      // Mock successful API response
      final mockResponse = Response(
        data: {
          'choices': [
            {
              'message': {'content': 'Hello world'}
            }
          ]
        },
        statusCode: 200,
        requestOptions: RequestOptions(path: ''),
      );

      when(mockHttpClient.post(
        'https://api.openai.com/v1/chat/completions',
        data: {
          'model': 'gpt-4',
          'messages': [
            {'role': 'user', 'content': 'Hello'}
          ],
          'max_tokens': 100,
          'temperature': 0.7,
        },
        options: anyNamed('options'),
      )).thenAnswer((_) async => mockResponse);

      final result = await aiService.generateCompletion(
        messages: [
          {'role': 'user', 'content': 'Hello'}
        ],
        maxTokens: 100,
      );

      expect(result, 'Hello world');
      verify(mockHttpClient.post(
        'https://api.openai.com/v1/chat/completions',
        data: {
          'model': 'gpt-4',
          'messages': [
            {'role': 'user', 'content': 'Hello'}
          ],
          'max_tokens': 100,
          'temperature': 0.7,
        },
        options: anyNamed('options'),
      )).called(1);
    });

    test('generateCompletion handles API errors gracefully', () async {
      // Mock API error response
      when(mockHttpClient.post(any,
              data: anyNamed('data'), options: anyNamed('options')))
          .thenThrow(DioException(
        requestOptions:
            RequestOptions(path: 'https://api.openai.com/v1/chat/completions'),
        response: Response(
          statusCode: 429,
          data: {
            'error': {'message': 'Rate limit exceeded'}
          },
          requestOptions: RequestOptions(path: ''),
        ),
      ));

      expect(
        () => aiService.generateCompletion(
          messages: [
            {'role': 'user', 'content': 'Hello'}
          ],
          maxTokens: 100,
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('generateCompletion handles malformed API response', () async {
      // Mock response with missing choices
      final mockResponse = Response(
        data: {'error': 'Invalid request'},
        statusCode: 200,
        requestOptions: RequestOptions(path: ''),
      );

      when(mockHttpClient.post(any,
              data: anyNamed('data'), options: anyNamed('options')))
          .thenAnswer((_) async => mockResponse);

      expect(
        () => aiService.generateCompletion(
          messages: [
            {'role': 'user', 'content': 'Hello'}
          ],
          maxTokens: 100,
        ),
        throwsA(isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('API error in response'),
        )),
      );
    });

    test('fetchModels throws when API call fails for OpenAI', () async {
      expect(
        () => AIService.fetchModels(AIProvider.openai, 'invalid-key'),
        throwsA(isA<Exception>()),
      );
    });

    test('fetchModels throws for empty API key for OpenAI', () async {
      expect(
        () => AIService.fetchModels(AIProvider.openai, ''),
        throwsA(isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('API key is required'),
        )),
      );
    });

    test('fetchModels allows empty API key for kobolcpp', () async {
      // This should not throw since kobolcpp doesn't require API key
      expect(
        () => AIService.fetchModels(AIProvider.kobolcpp, ''),
        returnsNormally,
      );
    });

    test('fetchModels returns static models for Anthropic', () async {
      final models =
          await AIService.fetchModels(AIProvider.anthropic, 'test-key');
      expect(models, contains('claude-3-5-sonnet-20241022'));
      expect(models, contains('claude-3-5-haiku-20241022'));
    });

    test('generateCompletion returns properly formatted responses for fakeai',
        () async {
      final fakeAiService = AIService(
        apiKey: '', // No API key needed for fakeai
        provider: AIProvider.fakeai,
        model: 'fakeai-fast',
        httpClient: mockHttpClient,
      );

      final result = await fakeAiService.generateCompletion(
        messages: [
          {'role': 'user', 'content': 'translate 2 pages of content'}
        ],
        maxTokens: 100,
      );

      expect(result, isNotEmpty);
      // Should return valid JSON
      expect(() => jsonDecode(result), returnsNormally);
      final json = jsonDecode(result);
      expect(json, contains('pages'));
      expect(json['pages'], isA<Map>());
      expect((json['pages'] as Map).length, equals(2));
      expect(json['pages'], contains('p0'));
      expect(json['pages'], contains('p1'));
    });

    test('fetchModels returns fake model list for fakeai', () async {
      final models = await AIService.fetchModels(AIProvider.fakeai, '');
      expect(models, contains('fakeai-fast'));
      expect(models, contains('fakeai-quality'));
      expect(models, contains('fakeai-creative'));
      expect(models.length, equals(3));
    });

    test('fakeai provider does not make HTTP calls', () async {
      final fakeAiService = AIService(
        apiKey: '',
        provider: AIProvider.fakeai,
        model: 'fakeai-fast',
        httpClient: mockHttpClient,
      );

      // Ensure no HTTP calls are made
      await fakeAiService.generateCompletion(
        messages: [
          {'role': 'user', 'content': 'test'}
        ],
        maxTokens: 100,
      );

      // Verify no interactions with the mock HTTP client
      verifyNever(mockHttpClient.post(any,
          data: anyNamed('data'), options: anyNamed('options')));
      verifyNever(mockHttpClient.get(any, options: anyNamed('options')));
    });
  });
}
