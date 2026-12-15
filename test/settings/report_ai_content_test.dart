import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/report/ai_content_report.dart';
import 'package:honyakuai/features/settings/presentation/report_ai_content.dart';

class _FakeReporter extends AiContentReporter {
  _FakeReporter({this.failure}) : super(url: 'https://example', key: 'k');

  final AiContentReportException? failure;
  final sent = <AiContentReport>[];

  @override
  Future<void> send(AiContentReport report) async {
    if (failure != null) throw failure!;
    sent.add(report);
  }
}

/// Report AI content sends only what the person entered, with the app,
/// version and model, and says so when the server turns it down.
void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'HonyakuAI',
      packageName: 'dev.anttila.honyakuai',
      version: '0.1.0',
      buildNumber: '22',
      buildSignature: '',
    );
  });

  Future<void> open(WidgetTester tester, _FakeReporter reporter) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiContentReporterProvider.overrideWithValue(reporter),
          selectedModelProvider.overrideWith((ref) => 'some-model'),
        ],
        child: const MaterialApp(home: Scaffold(body: ReportAiContentButton())),
      ),
    );
    await tester.tap(find.text('Report AI content'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-report-reason')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Harassment or bullying').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('ai-report-text')),
      'the passage',
    );
    await tester.pump();
  }

  testWidgets('sends the reason and the pasted passage', (tester) async {
    final reporter = _FakeReporter();
    await open(tester, reporter);
    await tester.tap(find.byKey(const Key('ai-report-send')));
    await tester.pumpAndSettle();

    final report = reporter.sent.single;
    expect(report.toJson()['app'], 'honyakuai');
    expect(report.toJson()['reason'], 'harassment');
    expect(report.content, 'the passage');
    expect(report.model, 'some-model');
    expect(report.appVersion, '0.1.0 (build 22)');
    expect(find.byKey(const Key('ai-report-send')), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('says so when there were too many reports', (tester) async {
    final reporter = _FakeReporter(
      failure: const AiContentReportException(tooMany: true),
    );
    await open(tester, reporter);
    await tester.tap(find.byKey(const Key('ai-report-send')));
    await tester.pumpAndSettle();
    expect(
      find.text('Too many reports this hour. Try again later.'),
      findsOneWidget,
    );
  });
}
