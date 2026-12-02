import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/services/analytics/feature_failures.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:url_launcher/url_launcher.dart';

/// The kind of reviewed page a link leads to.
enum OfficialLinkKind {
  issuer('issuer'),
  regulator('regulator'),
  preparation('preparation'),
  examReference('exam_reference');

  const OfficialLinkKind(this.wireName);
  final String wireName;
}

/// Opens a link from the reviewed catalog, or copies it when it cannot open.
///
/// For opted-in accounts this also records which catalog entry was opened
/// ([catalogId], never the URL). Use it only for official catalog links. Links
/// people add themselves and outside-study resources must not go through here:
/// the privacy notice says they are never recorded.
Future<void> openOfficialLink(
  BuildContext context,
  Uri url, {
  required OfficialLinkKind kind,
  required String catalogId,
  required String copiedMessage,
}) async {
  RecordProductEvent? record;
  try {
    record = ProviderScope.containerOf(context, listen: false)
        .read(productTelemetryProvider)
        .track;
  } catch (_) {
    // No ProviderScope (isolated widget tests): open without recording.
  }
  try {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw StateError('Link cannot be opened');
    }
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: url.toString()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(copiedMessage)));
    return;
  }
  if (record != null) {
    unawaited(record(ProductEventKind.externalResourceClicked, {
      'resource_id': catalogId,
      'provider_category': kind.wireName,
    }));
  }
}
