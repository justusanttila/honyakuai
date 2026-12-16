import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/beta.dart';
import 'package:honyakuai/features/settings/presentation/app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

enum _Feature { one, two }

PackageInfo _info(String build) => PackageInfo(
  appName: 'HonyakuAI',
  packageName: 'dev.anttila.honyakuai',
  version: '1.2.3',
  buildNumber: build,
);

void main() {
  tearDown(() => betaForTesting = null);

  test(
    'a build without beta features shows none and reads the public feed',
    () {
      betaForTesting = {};
      expect(isBetaBuild, isFalse);
      expect(isBeta(_Feature.one), isFalse);
      expect(honyakuFeedForThisBuild, honyakuUpdateFeed);
      expect(describeAppVersion(_info('42')), '1.2.3 (build 42)');
    },
  );

  test('a build with all beta features shows each and reads the beta feed', () {
    betaForTesting = {'all'};
    expect(isBetaBuild, isTrue);
    expect(isBeta(_Feature.one), isTrue);
    expect(isBeta(_Feature.two), isTrue);
    expect(honyakuFeedForThisBuild, honyakuBetaUpdateFeed);
    expect(describeAppVersion(_info('42')), '1.2.3 (build 42 beta)');
    expect(describeAppVersion(_info('')), '1.2.3 beta');
  });

  test('a build with some beta features shows only those', () {
    betaForTesting = {'two'};
    expect(isBetaBuild, isTrue);
    expect(isBeta(_Feature.one), isFalse);
    expect(isBeta(_Feature.two), isTrue);
  });
}
