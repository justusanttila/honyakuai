import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/translation/presentation/providers/novel_search.dart';
import 'package:honyakuai/features/translation/presentation/widgets/syosetu_import_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  // The scope's Drift streams close on a zero timer when the tree goes;
  // unmounting inside the test lets that timer run before it ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('dialog offers a link field, chapter counts and Import', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWith((_) => prefs)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSyosetuImportDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Web novel'), findsOneWidget);
    // The link, and the chapter to start at (1 unless chapters were read elsewhere).
    expect(find.byType(TextField), findsNWidgets(2));
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('syosetu-start-chapter')))
          .controller!
          .text,
      '1',
    );
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('10').selected, isTrue);
    for (final label in ['25', 'All', 'Custom']) {
      expect(chip(label).selected, isFalse);
    }
    expect(find.textContaining('.html'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Import'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await unmount(tester);
  });

  testWidgets('a novel picked in the search is filled in, not started', (
    tester,
  ) async {
    const link = 'https://ncode.syosetu.com/n0821go/';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWith((_) => prefs)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSyosetuImportDialog(context, link: link),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, link), findsOneWidget);
    // The options can still be set: nothing has started.
    expect(find.widgetWithText(FilledButton, 'Import'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '25'))
          .onSelected,
      isNotNull,
    );
    await unmount(tester);
  });

  testWidgets('a title from the chat hides the switch to translate titles', (
    tester,
  ) async {
    Future<void> open({String? title, String language = 'en'}) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWith((_) => prefs),
            targetLanguageProvider.overrideWith((_) => language),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSyosetuImportDialog(
                  context,
                  link: 'https://ncode.syosetu.com/n0821go/',
                  englishTitle: title,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    final titles = find.byKey(const Key('import-translate-title'));
    await open();
    expect(titles, findsOneWidget);
    await open(title: 'The Lamp Keeper');
    expect(titles, findsNothing);

    // The title isn't the one of another novel.
    await tester.enterText(
      find.byType(TextField).first,
      'https://ncode.syosetu.com/n1234ab/',
    );
    await tester.pumpAndSettle();
    expect(titles, findsOneWidget);

    // An English title is no help to a reader of another language.
    await open(title: 'The Lamp Keeper', language: 'fi');
    expect(titles, findsOneWidget);
    await unmount(tester);
  });

  test('only a store build asks the age, for 18+ links, once', () {
    final r18 = SyosetuNovelRef.fromUserInput(
      'https://novel18.syosetu.com/n1234ab/',
    );
    final nocturne = SyosetuNovelRef.fromUserInput(
      'https://noc.syosetu.com/novelview/infotop/ncode/n1234ab/',
    );
    final general = SyosetuNovelRef.fromUserInput(
      'https://ncode.syosetu.com/n1234ab/',
    );
    bool asks(SyosetuNovelRef? novel, {bool store = true, bool ok = false}) =>
        asksAgeBeforeImport(storeBuild: store, confirmed: ok, novel: novel);
    expect(asks(r18), isTrue);
    expect(asks(nocturne), isTrue);
    expect(asks(general), isFalse);
    expect(asks(null), isFalse);
    expect(asks(r18, store: false), isFalse);
    expect(asks(r18, ok: true), isFalse);
  });

  testWidgets('a store build asks the age before importing an 18+ link, '
      'and Cancel imports nothing', (tester) async {
    const link = 'https://novel18.syosetu.com/n1234ab/';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWith((_) => prefs),
          storeBuildProvider.overrideWithValue(true),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSyosetuImportDialog(context, link: link),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Import'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('syosetu-age-question')), findsOneWidget);
    expect(find.text('Are you 18 or older?'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('syosetu-age-question')),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('syosetu-age-question')), findsNothing);
    // Nothing started: the options and Import are still there.
    expect(find.widgetWithText(FilledButton, 'Import'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await unmount(tester);
  });
}
