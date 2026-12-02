import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../widgets/support/minor_amount.dart';
import '../../widgets/support/operating_costs_card.dart';

export '../../widgets/support/minor_amount.dart' show formatMinorAmount;

/// Owner view of voluntary support and recorded costs (marketing plan
/// MKT-103 and MKT-204; `admin_support_summary`). Admins only: the server
/// refuses everyone else. It shows what the payment provider's signed events
/// recorded, by month and currency, and the costs an admin typed in.
/// Processor fees are not in those events, so no figure here is what reached
/// the bank.
class SupportSummaryScreen extends StatefulWidget {
  const SupportSummaryScreen({super.key, this.rpc, this.now});

  /// Test seam; defaults to Supabase.
  final SupportRpc? rpc;

  /// Test seam for the month the cost form starts on.
  final DateTime Function()? now;

  @override
  State<SupportSummaryScreen> createState() => _SupportSummaryScreenState();
}

class _SupportSummaryScreenState extends State<SupportSummaryScreen> {
  Map<String, dynamic>? _summary;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<dynamic> _rpc(String fn, [Map<String, dynamic>? params]) =>
      widget.rpc != null
      ? widget.rpc!(fn, params)
      : Supabase.instance.client.rpc(fn, params: params);

  /// [keepShowing] reloads the totals behind what is on screen, so the cost
  /// list is not torn down while an admin is working in it.
  Future<void> _load({bool keepShowing = false}) async {
    if (!keepShowing) {
      setState(() {
        _summary = null;
        _error = null;
      });
    }
    try {
      final answer = await _rpc('admin_support_summary');
      if (mounted) {
        setState(() => _summary = Map<String, dynamic>.from(answer as Map));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load the summary. Admins only.');
      }
    }
  }

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  List<_MonthRow> _rows(Map<String, dynamic> s) {
    final rows = <String, _MonthRow>{};
    _MonthRow row(Map m) => rows.putIfAbsent(
      '${m['month']}|${m['currency']}',
      () => _MonthRow('${m['month']}', '${m['currency']}'),
    );
    for (final m in (s['months'] as List? ?? const [])) {
      if (m is! Map) continue;
      row(m)
        ..payments = _int(m['payments'])
        ..gross = _int(m['gross_minor'])
        ..refunded = _int(m['refunded_minor'])
        ..withdrawn = _int(m['dispute_withdrawn_minor'])
        ..reinstated = _int(m['dispute_reinstated_minor'])
        ..net = _int(m['net_before_fees_minor']);
    }
    for (final c in (s['costs'] as List? ?? const [])) {
      if (c is! Map) continue;
      row(c).cost = _int(c['cost_minor']);
    }
    return rows.values.toList()..sort((a, b) {
      final byMonth = b.month.compareTo(a.month);
      return byMonth != 0 ? byMonth : a.currency.compareTo(b.currency);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = _summary;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Support and costs'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _load,
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Recorded from the payment provider\'s signed events. '
                  'Processor fees are not in those events, so no figure here '
                  'is what reached the bank. Compare with the provider\'s '
                  'payout report before relying on it.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                _Section(
                  keyName: 'support-status',
                  title: 'Status',
                  lines: [
                    s['switch_on'] == true
                        ? 'Voluntary support is switched on.'
                        : 'Voluntary support is switched off. No link is '
                              'shown and no event is recorded.',
                    s['payment_page_set'] == true
                        ? 'A payment page is set.'
                        : 'No payment page is set.',
                    s['last_event_at'] == null
                        ? 'No live event has been recorded.'
                        : 'Last live event recorded: ${s['last_event_at']}',
                    if (_int(s['test_events']) > 0)
                      'Test-mode events (never counted as money): '
                          '${_int(s['test_events'])}',
                  ],
                ),
                for (final r in _rows(s))
                  _Section(
                    keyName: 'support-month-${r.month}-${r.currency}',
                    title: '${r.month} · ${r.currency.toUpperCase()}',
                    lines: [
                      'Payments: ${r.payments}, ${formatMinorAmount(r.gross, r.currency)}',
                      if (r.refunded > 0)
                        'Refunded: ${formatMinorAmount(r.refunded, r.currency)}',
                      if (r.withdrawn > 0 || r.reinstated > 0)
                        'Disputes: ${formatMinorAmount(r.withdrawn, r.currency)} taken '
                            'back, ${formatMinorAmount(r.reinstated, r.currency)} returned',
                      'Net before fees: ${formatMinorAmount(r.net, r.currency)}',
                      'Recorded costs: ${formatMinorAmount(r.cost, r.currency)}',
                      'Net before fees, less recorded costs: '
                          '${formatMinorAmount(r.net - r.cost, r.currency)}',
                    ],
                  ),
                if (_rows(s).isEmpty)
                  const _Section(
                    keyName: 'support-empty',
                    title: 'Months',
                    lines: ['Nothing has been recorded.'],
                  ),
                OperatingCostsCard(
                  rpc: _rpc,
                  now: widget.now,
                  onChanged: () => _load(keepShowing: true),
                ),
                _Section(
                  keyName: 'support-recurring',
                  title: 'Recurring support',
                  lines: [
                    'Started: ${_int((s['recurring'] as Map?)?['started'])}',
                    'Cancelled: ${_int((s['recurring'] as Map?)?['cancelled'])}',
                    'Cancelling and refunding are done at the payment '
                        'provider. Switching support off hides the link; it '
                        'does not cancel anyone\'s recurring payment.',
                  ],
                ),
                _Section(
                  keyName: 'support-not-recorded',
                  title: 'Not recorded here',
                  lines: [
                    for (final m in (s['not_recorded'] as List? ?? const []))
                      if (m is Map) '${m['measure']}: ${m['reason']}',
                  ],
                ),
              ],
            ),
    );
  }
}

class _MonthRow {
  _MonthRow(this.month, this.currency);

  final String month;
  final String currency;
  int payments = 0;
  int gross = 0;
  int refunded = 0;
  int withdrawn = 0;
  int reinstated = 0;
  int net = 0;
  int cost = 0;
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.lines,
    required this.keyName,
  });

  final String title;
  final List<String> lines;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: Key(keyName),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final l in lines) Text(l),
          ],
        ),
      ),
    );
  }
}
