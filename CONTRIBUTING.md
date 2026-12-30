# Contributing to Honyaku AI

Thanks for helping. This is a small project run by one developer, so a
focused change with a clear reason is the easiest to take in.

## Before you start

Open an issue in this repository for bugs and ideas; the form asks for
the version and device. For anything bigger than a small fix, open one
before you start, so we can agree on the approach before you spend time on
it.

## Building

The shared packages (`multi_provider_ai`, `conversation_ui`,
`drift_row_sync`, `encrypted_sync`, `anttila_updater`, `account_databases`,
`read_aloud` and `speech_input`) come from their own repositories, each at the commit
`pubspec.yaml` pins. To change one together with the app, check it out and
point a `pubspec_overrides.yaml` at it. [technical_architecture.md](technical_architecture.md)
describes how it is built.

```sh
flutter pub get
flutter run --dart-define-from-file=cloud.json
```

### Android builds

```bash
flutter build apk --release --target-platform android-arm64
```

The release build is signed with `android/key.properties` (or the
`ANDROID_*` environment variables) when there is one, and with the
machine's debug key otherwise, in which case an APK built on another
machine doesn't install over it.
Picked books and glossaries are copied into the app's own storage, since
Android gives no lasting path to the original, and exports go through the
system's save dialog. Background work lives in
`lib/services/background_work.dart` and can be turned off in Settings.

### Builds on GitHub

`Build` in the Actions tab (Run workflow) builds for Android (APK), Windows,
Linux, macOS and iOS, and for Google Play, the App Store and the Microsoft
Store, with a box for each and boxes to send the store builds in. Its
channel makes a public or a beta build. The build number is
the part after the "+" of `version:` in `pubspec.yaml`: each run raises it
by one on `main`, pushes that, and names every file after the version and
that number. `CI` runs analyze and a smoke set of
tests on pull requests, and the full suite when started by hand.

To build on a computer, `git pull`, raise the number by one, build, and
commit and push the change; `flutter build` reads the number by itself.
Without a number of its own, a computer build won't install over a GitHub
build that has the same one.

Both read `PACKAGES_TOKEN`, a token that can read the shared packages
(`multi_provider_ai`, `conversation_ui`, `drift_row_sync`, `encrypted_sync`,
`anttila_updater`, `account_databases`, `read_aloud` and `speech_input`),
which are checked out at the commits `pubspec.yaml` pins. `Build` also reads:

- `ANDROID_KEYSTORE` (the .jks file, base64), `ANDROID_KEYSTORE_PASSWORD`,
  `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`: the APK's signing key.
  Without them the APK is signed with a throwaway debug key.
- The secrets of the store builds, listed at the top of
  `.github/workflows/build.yml`.

### Store builds

A build for a store is made with `--dart-define=APP_STORE=...` (`play`,
`appstore`, `msstore`). It then leaves updates to that store instead of the
update feed on anttila.dev; a Flatpak or Snap is recognised as it runs and
needs no flag. `APP_STORE=play` also leaves the permission to install
packages out of the Android build, which Google Play requires.
anttila_updater's README has the details.

```sh
flutter build appbundle --release --dart-define=APP_STORE=play
```

The Build workflow makes them with its Google Play, App Store and Mac App
Store boxes, and can send the App Store ones to App Store Connect for
TestFlight. The App Store builds need the signing secrets listed at the top
of the workflow; the Play bundle is signed with the same key as the APK.

## Checks

```sh
dart format <the files you changed>
flutter analyze
flutter test -j $(nproc)
```

After changing Drift tables or generated models, run
`dart run build_runner build`.

## The user guide

The guide on anttila.dev is kept here, in `docs/guide/`: one Markdown file
a section, with `title`, `category`, `icon` and `order` in its front
matter and HTML in its body. Change it in the same pull request as the
feature. The Release workflow in
[anttila.dev-releases](https://github.com/justusanttila/anttila.dev-releases)
copies it to the site with each release, so the site shows the guide of
the version that is out.

## Writing the change

- Match the surrounding code. Comments are plain prose about what happens
  and why, not a restatement of the code.
- A behaviour fix comes with a test that fails without it.
- Keep a pull request to one topic. The commit subject says the visible
  change; the body says the cause.
- Run the full suite locally before a pull request: CI runs analyze and
  only a smoke set of tests (the full suite when started by hand).

## License

By contributing you agree that your contribution is licensed under this
repository's license, FSL-1.1-ALv2 ([LICENSE.md](LICENSE.md)). Please sign off your commits
(`git commit -s`) to certify the
[Developer Certificate of Origin](https://developercertificate.org/).

## Security

Please don't report security problems in public issues; see
[SECURITY.md](SECURITY.md).
