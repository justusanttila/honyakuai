import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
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
          'messages': [{'role': 'user', 'content': 'Hello'}],
          'max_tokens': 100,
          'temperature': 0.7,
        },
        options: anyNamed('options'),
      )).thenAnswer((_) async => mockResponse);

      final result = await aiService.generateCompletion(
        messages: [{'role': 'user', 'content': 'Hello'}],
        maxTokens: 100,
      );

      expect(result, 'Hello world');
      verify(mockHttpClient.post(
        'https://api.openai.com/v1/chat/completions',
        data: {
          'model': 'gpt-4',
          'messages': [{'role': 'user', 'content': 'Hello'}],
          'max_tokens': 100,
          'temperature': 0.7,
        },
        options: anyNamed('options'),
      )).called(1);
    });

    test('generateCompletion handles API errors gracefully', () async {
      // Mock API error response
      when(mockHttpClient.post(any, data: anyNamed('data'), options: anyNamed('options')))
          .thenThrow(DioException(
            requestOptions: RequestOptions(path: 'https://api.openai.com/v1/chat/completions'),
            response: Response(
              statusCode: 429,
              data: {'error': {'message': 'Rate limit exceeded'}},
              requestOptions: RequestOptions(path: ''),
            ),
          ));

      expect(
        () => aiService.generateCompletion(
          messages: [{'role': 'user', 'content': 'Hello'}],
          maxTokens: 100,
        ),
        throwsA(isA<DioException>()),
      );
    });

    test('generateCompletion handles malformed API response', () async {
      // Mock response with missing choices
      final mockResponse = Response(
        data: {'error': 'Invalid request'},
        statusCode: 200,
        requestOptions: RequestOptions(path: ''),
      );

      when(mockHttpClient.post(any, data: anyNamed('data'), options: anyNamed('options')))
          .thenAnswer((_) async => mockResponse);

      expect(
        () => aiService.generateCompletion(
          messages: [{'role': 'user', 'content': 'Hello'}],
          maxTokens: 100,
        ),
        throwsA(isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('API error in response'),
        )),
      );
    });

    test('fetchModels returns correct models for OpenAI', () async {
      final models = await AIService.fetchModels(AIProvider.openai, 'test-key');
      expect(models, contains('gpt-4'));
      expect(models, contains('gpt-4o'));
    });

    test('fetchModels returns static models for Anthropic', () async {
      final models = await AIService.fetchModels(AIProvider.anthropic, 'test-key');
      expect(models, contains('claude-3-5-sonnet-20241022'));
      expect(models, contains('claude-3-5-haiku-20241022'));
    });
  });
}