// The licences, as Honyaku AI shows them from Settings: a list beside the
// text of the one picked, under an ordinary bar, with the app's own licence
// and its font's among the packages'.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/utils/app_licenses.dart';
import 'package:honyakuai/features/settings/presentation/licenses_page.dart';

void main() {
  setUp(() {
    LicenseRegistry.reset();
    LicenseRegistry.addLicense(
      () => Stream.fromIterable(const [
        LicenseEntryWithLineBreaks(['zeta'], 'Zeta may be used freely.'),
        LicenseEntryWithLineBreaks(['alpha'], 'Alpha comes as is.'),
      ]),
    );
  });
  tearDown(LicenseRegistry.reset);

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: LicensesPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('on a wide window, the text of the package picked shows beside '
      'the list, under an ordinary bar', (tester) async {
    await open(tester, const Size(1400, 900));
    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight);
    expect(find.byType(Card), findsNothing);
    expect(
      tester.getTopLeft(find.text('alpha').first).dy,
      lessThan(tester.getTopLeft(find.text('zeta')).dy),
    );
    expect(find.text('Alpha comes as is.'), findsOneWidget);

    await tester.tap(find.text('zeta'));
    await tester.pumpAndSettle();
    expect(find.text('Zeta may be used freely.'), findsOneWidget);
    expect(find.text('Alpha comes as is.'), findsNothing);
  });

  testWidgets('on a phone, a package opens on its own page', (tester) async {
    await open(tester, const Size(400, 800));
    expect(find.text('Alpha comes as is.'), findsNothing);
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha comes as is.'), findsOneWidget);
  });

  test('Honyaku AI\'s own licence, the font\'s and the voices\' are listed '
      'beside the packages\', as plain text', () async {
    LicenseRegistry.reset();
    registerAppLicenses(honyakuAiLicenses);
    final entries = await LicenseRegistry.licenses.toList();
    expect(
      [for (final e in entries) ...e.packages],
      [
        'Honyaku AI',
        'Merriweather',
        'Phonon (reading aloud)',
        'Pocket TTS (reading aloud)',
      ],
    );
    final own = entries.first.paragraphs.map((p) => p.text).join('\n');
    expect(own, startsWith('Functional Source License, Version 1.1'));
    expect(own, contains('Copyright 2026 Justus Anttila'));
    expect(own, isNot(contains('#')));
    expect(
      entries[1].paragraphs.map((p) => p.text).join(' '),
      contains('SIL OPEN FONT LICENSE'),
    );
    expect(
      entries.last.paragraphs.map((p) => p.text).join(' '),
      contains('Apache License'),
    );
  });
}
