import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

/// Owner-facing release controls. All mutations are verified by database RPCs.
/// This route is deferred and never added to learner navigation.
class FeatureControlCenterScreen extends ConsumerStatefulWidget {
  final SiteFeatureService? service;
  const FeatureControlCenterScreen({super.key, this.service});

  @override
  ConsumerState<FeatureControlCenterScreen> createState() =>
      _FeatureControlCenterScreenState();
}

class _FeatureControlCenterScreenState
    extends ConsumerState<FeatureControlCenterScreen> {
  late final SiteFeatureService _service;
  List<AdminSiteFeature> _features = const [];
  List<AdminFeatureChange> _history = const [];
  bool _loading = true;
  bool _saving = false;
  bool _isAdmin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? SiteFeatureService();
    _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final admin = await _service.isAdmin();
      if (!mounted) return;
      if (!admin) {
        setState(() {
          _isAdmin = false;
          _features = const [];
          _history = const [];
          _loading = false;
        });
        return;
      }
      final features = await _service.listAdminFeatures();
      final history = await _service.listRecentChanges();
      if (!mounted) return;
      setState(() {
        _isAdmin = true;
        _features = features;
        _history = history;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'The control plane is unavailable or its migration has not '
            'been deployed. No feature settings were changed.';
        _loading = false;
      });
    }
  }

  Future<void> _askForChange(
    AdminSiteFeature feature, {
    required bool enabled,
    required String maturity,
  }) async {
    if (_saving || (enabled && !feature.releaseReady)) return;
    var reason = '';
    final recordedReason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refreshDialog) => AlertDialog(
          title: Text('Update ${feature.label}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Availability: ${enabled ? "On" : "Off"}'),
              Text(
                'Verification: ${maturity == "verified" ? "Verified" : "Experimental"}',
              ),
              if (maturity == 'verified' && feature.maturity != 'verified')
                const Padding(
                  key: Key('feature-verified-evidence'),
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Learners will no longer see the Experimental label. '
                    'In the reason, write what was checked, what was not, '
                    'who or what checked it, and where the evidence is.',
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('feature-change-reason'),
                onChanged: (value) => refreshDialog(() => reason = value),
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Audit reason (at least 8 characters)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: reason.trim().length < 8
                  ? null
                  : () => Navigator.of(ctx).pop(reason.trim()),
              child: const Text('Confirm change'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || recordedReason == null) return;
    setState(() => _saving = true);
    try {
      await _service.updateFeature(
        current: feature,
        enabled: enabled,
        maturity: maturity,
        reason: recordedReason,
      );
      if (!mounted) return;
      // Apply the operator change to this browser immediately.
      ref.invalidate(siteFeatureSnapshotProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Feature change recorded.')));
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Change rejected. Refresh the registry and review permissions, '
            'release readiness, and any concurrent edits.',
          ),
        ),
      );
      await _refresh();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The children's profiles switch is latched until a legal review is
  /// recorded; this is the only place an administrator records one.
  static const childProfilesKey = 'people.child_profiles';

  Future<void> _recordLegalReview() async {
    if (_saving) return;
    var reviewer = '';
    var summary = '';
    var reference = '';
    bool ready() =>
        reviewer.trim().length >= 3 &&
        reviewer.trim().length <= 200 &&
        summary.trim().length >= 20 &&
        summary.trim().length <= 4000 &&
        reference.trim().length >= 3 &&
        reference.trim().length <= 300;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refreshDialog) => AlertDialog(
          title: const Text("Record the children's profiles legal review"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Record the answers to the legal questions in the '
                  "children's profiles plan (section 2). This marks the "
                  'switch ready; it does not turn it on. The record is '
                  "kept and can't be changed here.",
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('legal-review-reviewer'),
                  onChanged: (v) => refreshDialog(() => reviewer = v),
                  maxLength: 200,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Who reviewed it',
                    helperText:
                        'For example, a law school clinic and the '
                        'supervising lawyer',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('legal-review-summary'),
                  onChanged: (v) => refreshDialog(() => summary = v),
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 4000,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText:
                        'Summary of the answers (at least 20 characters)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('legal-review-reference'),
                  onChanged: (v) => refreshDialog(() => reference = v),
                  maxLength: 300,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Reference',
                    helperText: 'For example, the date of the letter or email',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('legal-review-confirm'),
              onPressed: ready() ? () => Navigator.of(ctx).pop(true) : null,
              child: const Text('Record review'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      await _service.recordChildProfilesLegalReview(
        reviewer: reviewer,
        summary: summary,
        reference: reference,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Legal review recorded. The switch can now be turned on.',
          ),
        ),
      );
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The review was not recorded. Check you are signed in as an '
            'administrator and every field is filled in.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Feature Control Center'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _saving ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  TextButton(onPressed: _refresh, child: const Text('Retry')),
                ],
              ),
            )
          : !_isAdmin
          ? const Center(child: Text('Administrator access required.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'These are release controls, not proof of backend enforcement. '
                  'Entries marked planned are not yet wired; their OFF '
                  'position must not be mistaken for a live shutdown. '
                  'When connected, switches preserve user data. '
                  'Sensitive operations require server-side gates.',
                ),
                const SizedBox(height: 12),
                ..._features.map(
                  (feature) => Card(
                    key: ValueKey('feature-${feature.key}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(feature.label),
                            subtitle: Text(
                              '${feature.key} · ${feature.category} · '
                              '${feature.releaseReady ? "Connected after rollout" : "Planned; not yet connected"}',
                            ),
                            value: feature.enabled,
                            onChanged:
                                (_saving ||
                                    (!feature.releaseReady && !feature.enabled))
                                ? null
                                : (value) => _askForChange(
                                    feature,
                                    enabled: value,
                                    maturity: feature.maturity,
                                  ),
                          ),
                          Text(
                            feature.description,
                            style: theme.textTheme.bodySmall,
                          ),
                          if (feature.key == childProfilesKey &&
                              !feature.releaseReady)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Stays off until a legal review '
                                    'is recorded.',
                                  ),
                                  TextButton.icon(
                                    key: const Key(
                                      'feature-record-legal-review',
                                    ),
                                    onPressed: _saving
                                        ? null
                                        : _recordLegalReview,
                                    icon: const Icon(Icons.gavel),
                                    label: const Text(
                                      'Record the legal review',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Row(
                            children: [
                              const Text('Verification'),
                              const SizedBox(width: 12),
                              DropdownButton<String>(
                                value: feature.maturity,
                                items: const [
                                  DropdownMenuItem(
                                    value: 'experimental',
                                    child: Text('Experimental'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'verified',
                                    child: Text('Verified'),
                                  ),
                                ],
                                onChanged: _saving || !feature.releaseReady
                                    ? null
                                    : (status) {
                                        if (status != null &&
                                            status != feature.maturity) {
                                          _askForChange(
                                            feature,
                                            enabled: feature.enabled,
                                            maturity: status,
                                          );
                                        }
                                      },
                              ),
                              const Spacer(),
                              Text(
                                'Rev ${feature.revision}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ExpansionTile(
                    key: const Key('feature-audit-history'),
                    title: Text('Recent changes (${_history.length})'),
                    subtitle: const Text(
                      'Admin-only audit trail with the original reason',
                    ),
                    children: _history.isEmpty
                        ? const [
                            Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('No feature changes recorded.'),
                            ),
                          ]
                        : _history
                              .map(
                                (change) => ListTile(
                                  title: Text(
                                    '${change.key} · '
                                    '${change.nextEnabled ? "On" : "Off"} '
                                    '· revision ${change.newRevision}',
                                  ),
                                  subtitle: Text(
                                    '${change.reason}\n'
                                    '${change.changedAt?.toLocal().toString() ?? "Time unavailable"}'
                                    ' · Actor: ${change.actorId ?? "System"}',
                                  ),
                                  isThreeLine: true,
                                ),
                              )
                              .toList(),
                  ),
                ),
              ],
            ),
    );
  }
}
