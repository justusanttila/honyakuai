import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/app_logger.dart';

/// Opens [url] in the browser, or says so when it can't.
Future<void> openInBrowser(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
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
    messenger?.showSnackBar(
      SnackBar(content: Text('Could not open $url')),
    );
  }
}
