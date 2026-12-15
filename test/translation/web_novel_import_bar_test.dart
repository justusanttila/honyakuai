import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:honyakuai/features/translation/presentation/widgets/web_novel_import_bar.dart';

/// Imports whose state the test sets by hand.
class _Imports extends WebNovelImports {
  _Imports(super.ref);

  void show(List<WebNovelImport> jobs) => state = jobs;
}

void main() {
  late _Imports imports;

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        webNovelImportsProvider.overrideWith((ref) => imports = _Imports(ref)),
      ],
      child: const MaterialApp(
        home: Scaffold(body: Column(children: [WebNovelImportBar()])),
      ),
    ),
  );

  testWidgets('shows a running download and opens it again on tap', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byKey(const Key('web-novel-import-bar')), findsNothing);

    imports.show([
      const WebNovelImport(
        id: 1,
        label: 'https://ncode.syosetu.com/n1234ab/',
        name: 'My novel',
        loadsMore: true,
        progress: SyosetuImportProgress('episodes', 12, 40, 'Chapter 13'),
      ),
    ]);
    await tester.pump();

    expect(
      find.text('Loading chapters of My novel · 12 of 40 chapters'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.3,
    );

    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Load more chapters'), findsOneWidget);
    expect(find.text('Chapter 13'), findsOneWidget);
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
  });

  testWidgets('says when a download finishes', (tester) async {
    await pump(tester);
    const job = WebNovelImport(
      id: 1,
      label: 'https://ncode.syosetu.com/n1234ab/',
      name: 'My novel',
      loadsMore: true,
    );
    imports.show([job]);
    await tester.pump();
    imports.show([job.copyWith(stage: WebNovelImportStage.stopped)]);
    await tester.pump();

    expect(find.byKey(const Key('web-novel-import-bar')), findsNothing);
    expect(find.text('My novel: import stopped.'), findsOneWidget);
  });
}
