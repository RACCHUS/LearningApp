import 'package:flutter/material.dart';
import 'package:learning_pwa/services/analytics/analytics_notice.dart';

/// The whole optional analytics notice. The privacy screen and the opt-in
/// dialog both show this, so consent is never asked on a shorter text.
class ProductAnalyticsNotice extends StatelessWidget {
  const ProductAnalyticsNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('product-analytics-notice'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(productAnalyticsNoticeIntro),
        for (final kind in AnalyticsDataKind.values) ...[
          const SizedBox(height: 12),
          Text(kind.title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(kind.notice),
        ],
        const SizedBox(height: 12),
        const Text(productAnalyticsNeverNotice),
        const SizedBox(height: 12),
        const Text(productAnalyticsKeepNotice),
        const SizedBox(height: 12),
        const Text(productAnalyticsChangesNotice),
      ],
    );
  }
}
