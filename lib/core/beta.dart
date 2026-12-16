/// Features still in beta, shown only in builds made with them.
///
/// A build made with `--dart-define=BETA=all` (the Build workflow's Beta
/// features box), or with `BETA=` and a comma-separated list of feature
/// names, is a beta build: it shows those features, reads the beta update
/// feed, and says "beta" beside its version. Any other build is the same
/// app without their buttons and menus, on the same signing key, so either
/// installs over the other and works on the same books.
///
/// A feature in beta is a value of an enum of its own, asked about with
/// [isBeta]; its name is what `BETA=` lists. The data such a feature keeps
/// is read, kept and synced by every build, so a book edited in a build
/// without it loses nothing of its.
library;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

const String _betaDefine = String.fromEnvironment('BETA');

/// The beta feature names this build was made with; "all" for every one.
final Set<String> builtWithBeta = {
  for (final name in _betaDefine.split(','))
    if (name.trim().isNotEmpty) name.trim(),
};

/// What [isBeta] and [isBetaBuild] answer in tests, in place of what the
/// build was made with; null to go back to that.
@visibleForTesting
Set<String>? betaForTesting;

Set<String> get _beta => betaForTesting ?? builtWithBeta;

/// Whether this build shows [feature].
bool isBeta(Enum feature) =>
    _beta.contains('all') || _beta.contains(feature.name);

/// Whether this build was made with the beta features: it reads the beta
/// update feed, and its version says it is a beta build.
bool get isBetaBuild => _beta.isNotEmpty;

/// The version as About, the update check and problem reports show it:
/// with the build number, so a report names the very build, and "beta"
/// after it for a beta build.
String describeAppVersion(PackageInfo info) {
  final beta = isBetaBuild ? ' beta' : '';
  return info.buildNumber.isEmpty
      ? '${info.version}$beta'
      : '${info.version} (build ${info.buildNumber}$beta)';
}
