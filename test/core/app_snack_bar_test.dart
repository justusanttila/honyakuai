import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/presentation/app_snack_bar.dart';

void main() {
  late BuildContext pageContext;

  Widget app({ThemeData? theme}) => MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Builder(
        builder: (context) {
          pageContext = context;
          return const SizedBox.expand();
        },
      ),
    ),
  );

  testWidgets('shows at the top and goes by itself', (tester) async {
    await tester.pumpWidget(app());
    Snacks.of(pageContext).success('Saved');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Saved'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    expect(tester.getTopLeft(find.byType(SnackCard)).dy, lessThan(100));

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('a new one replaces the one on screen', (tester) async {
    await tester.pumpWidget(app());
    final snacks = Snacks.of(pageContext);
    snacks.info('First');
    await tester.pumpAndSettle();
    snacks.error('Second');
    await tester.pumpAndSettle();

    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    expect(find.byType(SnackCard), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('the action runs and closes it', (tester) async {
    await tester.pumpWidget(app());
    var pressed = 0;
    Snacks.of(
      pageContext,
    ).info('Added b1.2', actionLabel: 'Open', onAction: () => pressed++);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(find.text('Added b1.2'), findsNothing);
  });

  testWidgets('tapping it closes it', (tester) async {
    await tester.pumpWidget(app());
    Snacks.of(pageContext).warning('Choose a model first.');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose a model first.'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackCard), findsNothing);
  });

  test('dark theme keeps light text on dark cards', () {
    final dark = ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    );
    for (final kind in SnackKind.values) {
      final colors = SnackColors.of(kind, dark);
      expect(
        colors.background.computeLuminance(),
        lessThan(colors.foreground.computeLuminance()),
        reason: '$kind',
      );
    }
  });
}
