import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/content/content_freshness.dart';
import '../../models/pathways/pay_and_demand.dart';
import '../../providers/pay_and_demand_provider.dart';
import '../../theme/design_tokens.dart';
import '../content/freshness_label.dart';

/// Typical pay and job openings on a job page (GJ-4). Each figure says what
/// it is (national median or projection, United States, the named year), its
/// source and "as of", and the fixed sentence; each release carries its
/// freshness label. Shows nothing while `content.pay_and_demand` is off, on a
/// child's profile, while loading or on an error. Pay is left out for a
/// stated age under 18 (the server sends none).
class PayAndDemandCard extends ConsumerWidget {
  const PayAndDemandCard({
    super.key,
    required this.occupationCode,
    this.margin = EdgeInsets.zero,
  });

  final String occupationCode;

  /// Space around the card, only when it shows.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facts = ref.watch(payFactsProvider(occupationCode)).valueOrNull;
    if (facts == null) return const SizedBox.shrink();
    final showPayNone =
        !facts.payHidden && facts.wages != null && facts.annualMedian == null;
    if (facts.isEmpty && !showPayNone) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final value = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.bold,
    );

    return Card(
      key: const Key('pay-and-demand-card'),
      margin: margin,
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              PayTexts.heading,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: DesignTokens.space2),
            if (facts.hasPay) ...[
              Text(PayTexts.payLabel, style: theme.textTheme.labelLarge),
              Text(
                PayTexts.payValue(facts.annualMedian!),
                key: const Key('pay-value'),
                style: value,
              ),
              Text(
                PayTexts.payWhat(facts.wages!),
                style: theme.textTheme.bodyMedium,
              ),
              if (facts.payGroupCode != null)
                Text(PayTexts.payGroup(facts.payGroupCode!), style: small),
              Text(PayTexts.paySource(facts.wages!), style: small),
              ContentFreshnessLabel(
                kind: FreshnessItemKind.laborDataRelease,
                itemKey: '${facts.wages!.id}',
              ),
            ] else if (showPayNone)
              Text(
                PayTexts.payNone,
                key: const Key('pay-none'),
                style: theme.textTheme.bodyMedium,
              ),
            if (facts.hasOpenings) ...[
              if (facts.hasPay || showPayNone)
                const SizedBox(height: DesignTokens.space3),
              Text(PayTexts.openingsLabel, style: theme.textTheme.labelLarge),
              Text(
                PayTexts.openingsValue(facts.openingsThousands!),
                key: const Key('openings-value'),
                style: value,
              ),
              Text(
                PayTexts.openingsWhat(facts.projections!),
                style: theme.textTheme.bodyMedium,
              ),
              Text(PayTexts.openingsSource(facts.projections!), style: small),
              ContentFreshnessLabel(
                kind: FreshnessItemKind.laborDataRelease,
                itemKey: '${facts.projections!.id}',
              ),
            ],
            const SizedBox(height: DesignTokens.space2),
            Text(
              PayTexts.notAPromise,
              key: const Key('pay-not-a-promise'),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Typical pay and openings as short lines on a job card or in a list. Each
/// line names what it is, the year and BLS; the fixed sentence follows the
/// lines. Shows nothing when there is nothing to show.
class PayAndDemandLines extends ConsumerWidget {
  const PayAndDemandLines({
    super.key,
    required this.occupationCode,
    this.padding = const EdgeInsets.only(top: 4),
  });

  final String occupationCode;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facts = ref.watch(payFactsProvider(occupationCode)).valueOrNull;
    if (facts == null || facts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    return Padding(
      key: Key('pay-lines-${facts.code}'),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (facts.hasPay)
            Text(
              PayTexts.payLine(facts.annualMedian!, facts.wages!),
              style: style,
            ),
          if (facts.hasOpenings)
            Text(
              PayTexts.openingsLine(
                facts.openingsThousands!,
                facts.projections!,
              ),
              style: style,
            ),
          Text(
            PayTexts.notAPromise,
            style: style?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}
