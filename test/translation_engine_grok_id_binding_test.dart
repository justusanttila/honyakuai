import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

import 'ai_service_test.mocks.dart';

void main() {
  group('TranslationEngine Grok ID mapping', () {
    late MockHttpClientService mockHttpClient;
    late AIService aiService;

    setUp(() {
      mockHttpClient = MockHttpClientService();
      aiService = AIService(
        apiKey: 'test-key',
        provider: AIProvider.grok,
        model: 'grok-4-1-fast-non-reasoning',
        httpClient: mockHttpClient,
      );
    });

    test('leaves missing ids as original content without retry',
        () async {
      final firstArgs = {
        'translations': [
          {'id': 'c0_p0', 'text': 'A_EN'},
          {'id': 'c0_p2', 'text': 'C_EN'},
        ],
        'batch_summary': 'first pass',
        'glossary_entries': [],
      };

      when(mockHttpClient.post(
        'https://api.x.ai/v1/chat/completions',
        data: anyNamed('data'),
        options: anyNamed('options'),
        cancelToken: anyNamed('cancelToken'),
      )).thenAnswer((_) async {
        return Response(
          data: {
            'choices': [
              {
                'message': {
                  'tool_calls': [
                    {
                      'function': {
                        'name': 'submit_translation',
                        'arguments': jsonEncode(firstArgs),
                      }
                    }
                  ]
                }
              }
            ]
          },
          statusCode: 200,
          requestOptions: RequestOptions(path: ''),
        );
      });

      final result = await TranslationEngine.translateChaptersGrok(
        aiService: aiService,
        chapterHtmlList: const ['<p>A</p><p>B</p><p>C</p>'],
        glossary: const [],
        overallSummary: 'test',
        priorChapterSummaries: const [],
      );

      expect(result.translatedHtml, '<p>A_EN</p><p>B</p><p>C_EN</p>');
      verify(mockHttpClient.post(
        'https://api.x.ai/v1/chat/completions',
        data: anyNamed('data'),
        options: anyNamed('options'),
        cancelToken: anyNamed('cancelToken'),
      )).called(1);
    });
  });
}
