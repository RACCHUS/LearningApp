import 'package:flutter/material.dart';
import 'package:learning_pwa/services/analytics/analytics_eligibility.dart';
import 'package:learning_pwa/widgets/analytics/product_analytics_report_views.dart';

/// The "Who can opt in" tab of `/admin/analytics`: mark a confirmed adult as
/// able to opt in to product analytics, or take it back. Children are never
/// marked. Nothing is collected until the person reads the notice and opts in.
class AnalyticsEligibilityView extends StatefulWidget {
  const AnalyticsEligibilityView(
    this.summary, {
    super.key,
    required this.service,
    required this.onChanged,
  });

  final AnalyticsEligibilitySummary summary;
  final AnalyticsEligibilityService service;

  /// Called after a change, so that the counts are read again.
  final VoidCallback onChanged;

  @override
  State<AnalyticsEligibilityView> createState() =>
      _AnalyticsEligibilityViewState();
}

class _AnalyticsEligibilityViewState extends State<AnalyticsEligibilityView> {
  final _email = TextEditingController();
  bool _adult = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _hasEmail => _email.text.trim().isNotEmpty;

  Future<void> _set({required bool eligible}) async {
    final messenger = ScaffoldMessenger.of(context);
    final email = _email.text.trim();
    setState(() => _busy = true);
    String message;
    var changed = false;
    try {
      final outcome = await widget.service.set(
        email: email,
        eligible: eligible,
        confirmedAdult: eligible && _adult,
      );
      changed =
          outcome == EligibilityOutcome.allowed ||
          outcome == EligibilityOutcome.removed;
      message = switch (outcome) {
        EligibilityOutcome.allowed =>
          '$email can now opt in. Nothing is collected until they do.',
        EligibilityOutcome.removed =>
          '$email can no longer opt in. Their opt-in, if any, was withdrawn '
              'and their analytics events deleted.',
        EligibilityOutcome.unchanged =>
          eligible
              ? '$email could already opt in. Nothing changed.'
              : '$email could not opt in. Nothing changed.',
        EligibilityOutcome.notFound =>
          'No registered account uses $email. Guests cannot be marked. '
              'Nothing changed.',
      };
    } catch (_) {
      message = 'That did not work. Nothing was changed.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (changed) {
        _email.clear();
        _adult = false;
      }
    });
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (changed) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnalyticsSection(
          title: 'Who can opt in',
          about:
              'Only accounts you mark here are offered product analytics, and '
              'only adults may be marked. Marking someone collects nothing: '
              'they still read the notice and opt in themselves. Guests are '
              'never offered it. The period above does not apply.',
          children: [
            AnalyticsFigure('Registered accounts', '${s.registered}'),
            AnalyticsFigure('Can opt in', '${s.eligible}'),
            AnalyticsFigure('Opted in', '${s.optedIn}'),
          ],
        ),
        AnalyticsSection(
          title: 'Change one account',
          about:
              'Use the email the person signs in with. Each change is logged '
              'by account, not by email. Taking it back withdraws their '
              'opt-in and deletes their analytics events.',
          children: [
            TextField(
              key: const Key('eligibility_email'),
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Sign-in email',
                border: OutlineInputBorder(),
              ),
            ),
            CheckboxListTile(
              key: const Key('eligibility_adult'),
              value: _adult,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _adult = value ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'I have confirmed this person is an adult (18 or older)',
              ),
              subtitle: const Text(
                'Needed to allow someone, not to take it back.',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: _busy || !_hasEmail || !_adult
                      ? null
                      : () => _set(eligible: true),
                  child: const Text('Allow to opt in'),
                ),
                OutlinedButton(
                  onPressed: _busy || !_hasEmail
                      ? null
                      : () => _set(eligible: false),
                  child: const Text('Take it back'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
