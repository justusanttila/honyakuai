import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the licences of what an app bundles beside its packages (its own and
/// its fonts', keyed by the name the Licenses page lists them under) to the
/// licence registry. Each is read from the app's assets only when the
/// Licenses page asks.
void registerAppLicenses(Map<String, String> licenses, [AssetBundle? bundle]) {
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: name, value: asset) in licenses.entries) {
      final text = await (bundle ?? rootBundle).loadString(asset);
      yield LicenseEntryWithLineBreaks([name], plainLicense(text));
    }
  });
}

/// [text] without Markdown's heading marks, so a Markdown licence reads as
/// plain text.
@visibleForTesting
String plainLicense(String text) =>
    text.replaceAll(RegExp(r'^#+ +', multiLine: true), '');

/// What Honyaku AI bundles beside its packages, listed on the Licenses page:
/// its own licence, its reading font's, and that of the English dictionary the
/// voices read with. Kokoro's voices, downloaded for listening, have the same
/// licence and makers.
const honyakuAiLicenses = {
  'Honyaku AI': 'LICENSE.md',
  'Merriweather': 'assets/fonts/merriweather/OFL.txt',
  'Kokoro and Misaki (reading aloud)':
      'packages/local_speech/assets/english/LICENSE-misaki.txt',
};
