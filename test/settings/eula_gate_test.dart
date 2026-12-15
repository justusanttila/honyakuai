import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/legal/honyaku_eula.dart';
import 'package:honyakuai/features/settings/presentation/eula_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<bool?> open(WidgetTester tester, SharedPreferences prefs) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await EulaGate.showIfNeeded(context, prefs),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('the agreement is asked for once, and declining keeps asking', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await open(tester, prefs);
    expect(find.byType(EulaDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('eula-decline')));
    await tester.pumpAndSettle();
    expect(prefs.getInt(EulaGate.acceptedKey), isNull);

    await open(tester, prefs);
    expect(find.byType(EulaDialog), findsOneWidget, reason: 'not agreed yet');
    await tester.tap(find.byKey(const Key('eula-agree')));
    await tester.pumpAndSettle();
    expect(prefs.getInt(EulaGate.acceptedKey), honyakuEulaVersion);

    await open(tester, prefs);
    expect(find.byType(EulaDialog), findsNothing, reason: 'agreed already');
  });

  testWidgets('an older agreement asks again, saying it changed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      EulaGate.acceptedKey: honyakuEulaVersion - 1,
    });
    final prefs = await SharedPreferences.getInstance();
    await open(tester, prefs);
    if (honyakuEulaVersion > 1) {
      expect(find.text('Updated License Agreement'), findsOneWidget);
    } else {
      expect(find.text('License Agreement'), findsOneWidget);
    }
  });
}
