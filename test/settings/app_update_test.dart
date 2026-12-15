import 'dart:convert';
import 'dart:typed_data';

import 'package:anttila_updater/anttila_updater.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:honyakuai/features/settings/presentation/app_update.dart';

/// Settings' update row checks HonyakuAI's feed and offers Update now only
/// for a file it can install here, from a signed feed.
void main() {
  // The feed's file is a Windows installer, which Windows installs.
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  late SimpleKeyPair key;
  late String publicKey;

  setUpAll(() async {
    key = await Ed25519().newKeyPair();
    publicKey = base64.encode((await key.extractPublicKey()).bytes);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'HonyakuAI',
      packageName: 'dev.anttila.honyakuai',
      version: '0.1.0',
      buildNumber: '40',
      buildSignature: '',
    );
  });

  List<int> feed(String version, {int? build}) => utf8.encode(
    jsonEncode({
      'schema_version': 2,
      'download_page_url': 'https://anttila.dev/honyakuai/download',
      'releases': [
        {
          'version': version,
          'build': ?build,
          'artifacts': [
            {
              'filename': 'HonyakuAI-$version-windows-x64-setup.exe',
              'platform': 'windows',
              'arch': 'x64',
              'type': 'installer',
              'size_bytes': 3,
              'sha256': 'abc',
              'download_url': 'https://files/setup.exe',
            },
          ],
        },
      ],
    }),
  );

  Future<UpdateChecker> checker(
    String version, {
    bool signed = true,
    int? build,
  }) async {
    final body = feed(version, build: build);
    final signature = await Ed25519().sign(body, keyPair: key);
    return UpdateChecker(
      feedUrl: honyakuUpdateFeed,
      signature: FeedSignature([publicKey]),
      dio: Dio()
        ..httpClientAdapter = _Files({
          honyakuUpdateFeed: body,
          if (signed)
            '$honyakuUpdateFeed.sig': utf8.encode(
              base64.encode(signature.bytes),
            ),
        }),
    );
  }

  Future<void> check(WidgetTester tester, UpdateChecker checker) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UpdateTile(checker: checker)),
      ),
    );
    await tester.tap(find.text('Check for updates'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a signed feed with a newer version offers Update now', (
    tester,
  ) async {
    await check(tester, (await tester.runAsync(() => checker('0.2.0')))!);
    expect(find.text('Version 0.2.0 is out.'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
  }, variant: windows);

  testWidgets('an unsigned feed offers the download', (tester) async {
    await check(
      tester,
      (await tester.runAsync(() => checker('0.2.0', signed: false)))!,
    );
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Update now'), findsNothing);
  }, variant: windows);

  testWidgets('the same version is up to date', (tester) async {
    await check(tester, (await tester.runAsync(() => checker('0.1.0')))!);
    expect(find.text('HonyakuAI is up to date.'), findsOneWidget);
  }, variant: windows);

  testWidgets('a newer build of the same version is offered', (tester) async {
    await check(
      tester,
      (await tester.runAsync(() => checker('0.1.0', build: 41)))!,
    );
    expect(find.text('Version 0.1.0 (build 41) is out.'), findsOneWidget);
  }, variant: windows);

  testWidgets('the build that is out is up to date', (tester) async {
    await check(
      tester,
      (await tester.runAsync(() => checker('0.1.0', build: 40)))!,
    );
    expect(find.text('HonyakuAI is up to date.'), findsOneWidget);
  }, variant: windows);

  testWidgets('a Microsoft Store build names the store', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UpdateTile(distribution: Distribution.microsoftStore),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('HonyakuAI gets its updates from Microsoft Store.'),
      findsOneWidget,
    );
    expect(find.text('Check for updates'), findsNothing);
  });

  testWidgets('a Flatpak links to Flathub', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: UpdateTile(distribution: Distribution.flatpak)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open Flathub'), findsOneWidget);
  });

  testWidgets("Google Play's update is Update now, not the feed's", (
    tester,
  ) async {
    final play = UpdateChecker(
      feedUrl: honyakuUpdateFeed,
      distribution: Distribution.googlePlay,
      store: honyakuStore,
      dio: Dio()..httpClientAdapter = _Files({}),
      play: _Play(const PlayUpdate(available: true, versionCode: 41)),
    );
    await check(tester, play);
    expect(find.text('Version build 41 is out.'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
  });

  test('release notes lose their Markdown marks', () {
    expect(
      plainNotes("### What's New\n- **Sync**: scripts on every device"),
      "What's New\n- Sync: scripts on every device",
    );
  });
}

/// Serves fixed bodies by URL; anything else is a 404.
class _Files implements HttpClientAdapter {
  _Files(this.bodies);

  final Map<String, List<int>> bodies;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = bodies[options.uri.toString()];
    return body == null
        ? ResponseBody.fromString('Not found', 404)
        : ResponseBody.fromBytes(body, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// Google Play with an update ready.
class _Play implements PlayUpdates {
  const _Play(this.result);

  final PlayUpdate result;

  @override
  Future<PlayUpdate?> check() async => result;

  @override
  Future<bool> update() async => true;
}
