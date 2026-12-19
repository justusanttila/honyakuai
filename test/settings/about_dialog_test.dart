import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/settings/presentation/about_honyakuai.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'HonyakuAI',
      packageName: 'dev.anttila.honyakuai',
      version: '0.1.0',
      buildNumber: '40',
      buildSignature: '',
    );
  });

  testWidgets('About shows the version, contact, guide, update check and '
      'licences', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAboutHonyakuAI(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('HonyakuAI'), findsOneWidget);
    expect(find.text('Version 0.1.0 (build 40)'), findsOneWidget);
    expect(find.text('support@anttila.dev'), findsOneWidget);
    expect(find.byKey(const Key('about-guide')), findsOneWidget);
    expect(find.byKey(const Key('about-licenses')), findsOneWidget);
    expect(find.byKey(const Key('about-report-problem')), findsOneWidget);
    // Checking for updates lives here rather than in Settings.
    expect(find.byKey(const Key('about-updates')), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);

    await tester.tap(find.byKey(const Key('about-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AboutHonyakuAI), findsNothing);
  });
}
