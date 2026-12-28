import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/project_provider.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/glossary/presentation/providers/glossary_provider.dart';
import 'package:honyakuai/features/glossary/presentation/widgets/glossary_editor_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('an entry is saved without stray spaces, and not over another', (
    tester,
  ) async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    late int project;
    await tester.runAsync(() async {
      project = await db.projectsDao.ensureProject();
      container.read(currentProjectIdProvider.notifier).state = project;
      final manager = container.read(glossaryManagerProvider.notifier);
      await manager.addEntry(
        GlossaryEntry(term: '王', preferredEnglish: 'King'),
      );
      await manager.addEntry(
        GlossaryEntry(term: '魔王', preferredEnglish: 'Demon King'),
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<List<String>> saved() async => [
      for (final entry in (await tester.runAsync(
        () => db.glossaryDao.getProjectUserEntries(project),
      ))!)
        '${entry.term}=${entry.preferredEn}',
    ];

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: GlossaryEditorDialog())),
      ),
    );
    await settle();
    await tester.tap(find.byIcon(Icons.edit).first);
    await settle();

    await tester.enterText(find.widgetWithText(TextField, 'King'), '  ');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.text('Edit Entry'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '  '), ' Ruler ');
    await tester.enterText(find.widgetWithText(TextField, '王'), '魔王 ');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.text('Edit Entry'), findsOneWidget);
    expect(await saved(), ['王=King', '魔王=Demon King']);

    await tester.enterText(find.widgetWithText(TextField, '魔王 '), '国王 ');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.text('Edit Entry'), findsNothing);
    expect(await saved(), ['国王=Ruler', '魔王=Demon King']);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    await tester.runAsync(() async {
      container.dispose();
      await db.close();
    });
  });
}
