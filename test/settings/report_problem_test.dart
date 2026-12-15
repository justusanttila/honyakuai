import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:honyakuai/features/report/problem_report.dart';
import 'package:honyakuai/features/settings/presentation/report_problem.dart';

class _FakeReporter extends ProblemReporter {
  _FakeReporter({this.failure}) : super(url: 'https://example', key: 'k');

  final ProblemReportException? failure;
  final sent = <ProblemReport>[];

  @override
  Future<void> send(ProblemReport report) async {
    if (failure != null) throw failure!;
    sent.add(report);
  }
}

/// Report a problem sends only what the person typed, with the app and
/// version, takes an email only when it looks like one, and says so when
/// the server turns the report down.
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
        overrides: [problemReporterProvider.overrideWithValue(reporter)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => ReportProblemDialog.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder sendButton() => find.widgetWithText(FilledButton, 'Send report');

  testWidgets('sends what happened with the version', (tester) async {
    final reporter = _FakeReporter();
    await open(tester, reporter);

    expect(tester.widget<FilledButton>(sendButton()).onPressed, isNull);
    await tester.enterText(
      find.widgetWithText(TextField, 'What happened'),
      'The EPUB would not open',
    );
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    final report = reporter.sent.single;
    expect(report.app, 'honyakuai');
    expect(report.kind, ProblemKind.bug);
    expect(report.message, 'The EPUB would not open');
    expect(report.email, isNull);
    expect(report.appVersion, '0.1.0 (build 22)');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('takes an email only when it looks like one', (tester) async {
    final reporter = _FakeReporter();
    await open(tester, reporter);

    await tester.enterText(
      find.widgetWithText(TextField, 'What happened'),
      'Please add Korean',
    );
    final email = find.byKey(const Key('report-problem-email'));
    await tester.enterText(email, 'me@');
    await tester.pump();
    expect(find.text('Not an email address'), findsOneWidget);
    expect(tester.widget<FilledButton>(sendButton()).onPressed, isNull);

    await tester.enterText(email, 'me@example.com');
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(reporter.sent.single.email, 'me@example.com');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('says so when there were too many reports', (tester) async {
    final reporter = _FakeReporter(
      failure: const ProblemReportException(tooMany: true),
    );
    await open(tester, reporter);
    await tester.enterText(
      find.widgetWithText(TextField, 'What happened'),
      'Again',
    );
    await tester.pump();
    await tester.tap(sendButton());
    await tester.pumpAndSettle();

    expect(
      find.text('Too many reports this hour. Try again later.'),
      findsOneWidget,
    );
  });
}
