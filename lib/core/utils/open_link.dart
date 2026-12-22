import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/app_logger.dart';
import '../presentation/app_snack_bar.dart';

/// Opens [url] in the browser, or says so when it can't.
Future<void> openInBrowser(BuildContext context, String url) async {
  final snacks = Snacks.of(context);
  var opened = false;
  try {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  } catch (e) {
    AppLogger().w('Could not open $url: $e');
  }
  if (!opened) {
    snacks.error('Could not open $url');
  }
}

/// Looks [words] up on the web, in the browser.
Future<void> searchTheWeb(BuildContext context, String words) {
  final query = words.replaceAll(RegExp(r'\s+'), ' ').trim();
  return openInBrowser(context, webSearchUrl(query));
}

/// The longest search sent: a whole paragraph finds its page as well by its
/// start, and search engines cut off longer ones.
const _maxQuery = 150;

@visibleForTesting
String webSearchUrl(String query) => Uri.https('www.google.com', '/search', {
  'q': query.characters.take(_maxQuery).toString(),
}).toString();
