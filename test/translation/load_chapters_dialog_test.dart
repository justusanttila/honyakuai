import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/features/books/presentation/book_providers.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:honyakuai/features/translation/presentation/widgets/load_chapters_dialog.dart';
import 'package:honyakuai/features/translation/presentation/widgets/syosetu_import_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Notes what each import asks the site for, without running it.
class _Imports extends WebNovelImports {
  _Imports(super.ref);

  final started = <({String label, bool loadsMore, int? limit})>[];

  @override
  int start(
    String label,
    WebNovelImportStart run, {
    int? projectId,
    String? name,
    bool loadsMore = false,
    bool readAsIs = false,
    String? englishTitle,
    bool quiet = false,
  }) {
    final importer = _Importer();
    run(importer, SyosetuCancelToken(), (_) {}).ignore();
    started.add((
      label: importer.input!,
      loadsMore: loadsMore,
      limit: importer.limit,
    ));
    return 1;
  }

  void show(WebNovelImport job) => state = [job];
}

class _Importer extends Fake implements SyosetuImporter {
  String? input;
  int? limit;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #importFromInput) {
      input = invocation.positionalArguments.first as String;
      limit = invocation.namedArguments[#maxNewEpisodes] as int?;
      return Future<SyosetuImportResult>.error('not run');
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  const bookId = 'syosetu-n1234ab';
  final novel = SyosetuNovelRef.fromUserInput(
    'https://ncode.syosetu.com/n1234ab/',
  )!;
  late _Imports imports;

  Future<void> open(WidgetTester tester, {required int more}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          webNovelImportsProvider.overrideWith(
            (ref) => imports = _Imports(ref),
          ),
          newChaptersOnSiteProvider(bookId).overrideWithValue(more),
          bookProvider(bookId).overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showLoadChaptersDialog(
                  context,
                  bookId: bookId,
                  novel: novel,
                ),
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

  bool picked(WidgetTester tester, String label) => tester
      .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
      .selected;

  Future<void> load(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('load-chapters')));
    await tester.pumpAndSettle();
    expect(find.byType(LoadChaptersDialog), findsNothing);
  }

  testWidgets('asks only how many, and loads that many from the book\'s page', (
    tester,
  ) async {
    await open(tester, more: 37);
    expect(find.byType(SyosetuImportDialog), findsNothing);
    // The link is shown, but there is nothing to type it in.
    expect(find.textContaining('n1234ab'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(picked(tester, '10'), isTrue);
    expect(find.text('All 37'), findsOneWidget);
    // There aren't 50.
    expect(find.text('50'), findsNothing);

    await tester.tap(find.text('25'));
    await tester.pump();
    await load(tester);
    expect(imports.started, [
      (label: novel.toString(), loadsMore: true, limit: 25),
    ]);
  });

  testWidgets('a few new chapters are all picked', (tester) async {
    await open(tester, more: 3);
    expect(picked(tester, 'All 3'), isTrue);
    await load(tester);
    expect(imports.started.single.limit, isNull);
  });

  testWidgets('Custom takes a number typed in', (tester) async {
    await open(tester, more: 0);
    expect(find.text('All'), findsOneWidget);
    await tester.tap(find.text('Custom'));
    await tester.pump();
    FilledButton button() =>
        tester.widget(find.byKey(const Key('load-chapters')));
    expect(button().onPressed, isNull);
    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    expect(button().onPressed, isNull);
    await tester.enterText(find.byType(TextField), '17');
    await tester.pump();
    await load(tester);
    expect(imports.started.single.limit, 17);
  });

  testWidgets('a download that failed can be tried again', (tester) async {
    await open(tester, more: 3);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    final job = WebNovelImport(
      id: 1,
      label: novel.toString(),
      loadsMore: true,
      stage: WebNovelImportStage.failed,
      error: 'No connection',
    );
    // Nothing has asked for the imports yet.
    ProviderScope.containerOf(
      tester.element(find.text('open')),
    ).read(webNovelImportsProvider.notifier);
    imports.show(job);
    unawaited(showWebNovelImport(tester.element(find.text('open')), job));
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(LoadChaptersDialog), findsOneWidget);
  });
}
