import 'dart:async';
import 'dart:io';

import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/testing/fake_cloud.dart';
import 'package:encrypted_sync/testing/fake_keys.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/account/account_providers.dart';
import 'package:honyakuai/features/account/domain/library_sync.dart';
import 'package:honyakuai/features/account/presentation/sync_indicator.dart';
import 'package:material_ui/material_ui.dart';

import 'library_device.dart';

/// Holds the first question of a round for as long as [gate] is set, as a
/// slow connection does.
class _SlowBilling extends FakeBilling {
  _SlowBilling(this.server);

  final FakeServer server;
  Completer<void>? gate;
  var asked = 0;

  @override
  Future<SyncSubscription> syncSubscription(String app) async {
    asked++;
    await gate?.future;
    if (server.offline) throw const CloudUnavailable('offline');
    return super.syncSubscription(app);
  }
}

void main() {
  late FakeServer server;
  late Directory tmp;
  late _SlowBilling billing;
  late DateTime now;

  setUp(() {
    server = FakeServer();
    tmp = Directory.systemTemp.createTempSync('sync_at_launch_test');
    billing = _SlowBilling(server);
    now = DateTime(2026, 12, 29, 12);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  LibraryDevice device() => LibraryDevice(
    'phone',
    server,
    FakeKeyServer(),
    tmp,
    clock: () => now,
    billing: billing,
  );

  test('coming back to the app syncs at once, but not when the last round '
      'was a moment ago', () async {
    final phone = device();
    addTearDown(phone.dispose);
    await phone.signIn();
    await phone.sync.syncNow();
    expect(phone.sync.status, LibrarySyncStatus.synced);
    expect(billing.asked, 1);

    now = now.add(const Duration(seconds: 10));
    phone.sync.resumed();
    await phone.sync.idle;
    expect(billing.asked, 1);

    now = now.add(const Duration(hours: 3));
    phone.sync.resumed();
    await phone.sync.idle;
    expect(billing.asked, 2);

    server.offline = true;
    await phone.sync.syncNow();
    expect(phone.sync.status, LibrarySyncStatus.offline);
    server.offline = false;
    phone.sync.resumed();
    await phone.sync.idle;
    expect(phone.sync.status, LibrarySyncStatus.synced);
  });

  test('a round is at work from its first question on, and not once this '
      'device was found not to sync', () async {
    final phone = device();
    addTearDown(phone.dispose);
    await phone.sync.syncNow();
    expect(phone.sync.working, isFalse);

    await phone.signIn();
    billing.gate = Completer();
    final round = phone.sync.syncNow();
    await pumpEventQueue();
    expect(phone.sync.working, isTrue);
    billing.gate!.complete();
    await round;
    expect(phone.sync.status, LibrarySyncStatus.synced);
    expect(phone.sync.working, isFalse);

    server.minimumBuild = 99;
    now = now.add(const Duration(hours: 1));
    await phone.sync.syncNow();
    expect(phone.sync.status, LibrarySyncStatus.outdated);
    server.minimumBuild = 0;
    now = now.add(const Duration(hours: 1));
    billing.gate = Completer();
    final next = phone.sync.syncNow();
    await pumpEventQueue();
    expect(phone.sync.working, isFalse);
    billing.gate!.complete();
    await next;
  });

  testWidgets('a cloud out of reach is asked again after a few seconds', (
    tester,
  ) async {
    late LibraryDevice phone;
    await tester.runAsync(() async {
      phone = device();
      await phone.signIn();
      await phone.sync.syncNow();
    });
    server.offline = true;
    phone.sync.start();
    // Offline, a round reads nothing from the database, which would wait
    // for the real clock.
    await tester.pump(const Duration(milliseconds: 1));
    expect(phone.sync.status, LibrarySyncStatus.offline);
    final asked = billing.asked;
    await tester.pump(const Duration(seconds: 4));
    expect(billing.asked, asked);
    await tester.pump(const Duration(seconds: 2));
    expect(billing.asked, asked + 1);
    await tester.runAsync(phone.dispose);
  });

  testWidgets('beside the Library title a round that takes long shows, and '
      'a cloud out of reach', (tester) async {
    late LibraryDevice phone;
    await tester.runAsync(() async {
      phone = device();
      await phone.signIn();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          librarySyncProvider.overrideWith((ref) async => phone.sync),
        ],
        child: MaterialApp(
          home: Scaffold(appBar: AppBar(title: const SyncTitle('Library'))),
        ),
      ),
    );
    await tester.pump();

    // The round, and so the wait before it shows, is on the real clock.
    Future<void> wait(int milliseconds) => tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
    );
    await tester.runAsync(() async {
      billing.gate = Completer();
      phone.sync.requestSync();
    });
    await wait(300);
    await tester.pump();
    expect(find.text('Syncing…'), findsNothing, reason: 'only a moment yet');
    await wait(900);
    await tester.pump();
    expect(find.text('Syncing…'), findsOneWidget);

    await tester.runAsync(() async {
      billing.gate!.complete();
      await phone.sync.idle;
    });
    await tester.pump();
    expect(phone.sync.status, LibrarySyncStatus.synced);
    expect(find.text('Syncing…'), findsNothing);

    server.offline = true;
    await tester.runAsync(phone.sync.syncNow);
    await tester.pump();
    expect(find.text('Offline'), findsOneWidget);

    // Too narrow for the words: the icon alone, and nothing overflows.
    tester.view.physicalSize = const Size(230, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pump();
    expect(find.text('Offline'), findsNothing);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(phone.dispose);
  });
}
