import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'minor_amount.dart';

/// Calls an admin database function. A test seam; the screen passes Supabase.
typedef SupportRpc =
    Future<dynamic> Function(String fn, [Map<String, dynamic>? params]);

/// The categories the server accepts, with the label shown for each.
const operatingCostCategories = <String, String>{
  'hosting': 'Hosting',
  'domain': 'Domain',
  'ai': 'AI',
  'email': 'Email',
  'legal': 'Legal',
  'tools': 'Tools',
  'advertising': 'Advertising',
  'other': 'Other',
};

/// Costs an admin typed in (marketing plan MKT-204): the list, a form to add
/// one, and a way to take a mistaken entry out of the totals with a reason.
/// The server refuses anyone who is not an admin and checks every value
/// again. Nothing here checks a figure against a bank or an invoice.
class OperatingCostsCard extends StatefulWidget {
  const OperatingCostsCard({
    super.key,
    required this.rpc,
    required this.onChanged,
    this.now,
  });

  final SupportRpc rpc;

  /// Called after a cost is added or removed, so the totals can reload.
  final VoidCallback onChanged;

  /// Test seam for the month the form starts on.
  final DateTime Function()? now;

  @override
  State<OperatingCostsCard> createState() => _OperatingCostsCardState();
}

class _OperatingCostsCardState extends State<OperatingCostsCard> {
  List<Map<String, dynamic>>? _entries;
  int _total = 0;
  int _removed = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  Future<void> _load() async {
    try {
      final answer = Map<String, dynamic>.from(
        await widget.rpc('admin_list_operating_costs') as Map,
      );
      if (!mounted) return;
      setState(() {
        _entries = [
          for (final e in (answer['entries'] as List? ?? const []))
            if (e is Map) Map<String, dynamic>.from(e),
        ];
        _total = _int(answer['total']);
        _removed = _int(answer['removed']);
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load recorded costs.');
    }
  }

  Future<void> _add() async {
    final now = (widget.now ?? DateTime.now)().toUtc();
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddCostDialog(
        rpc: widget.rpc,
        month: '${now.year}-${now.month.toString().padLeft(2, '0')}',
      ),
    );
    if (added == true) {
      await _load();
      widget.onChanged();
    }
  }

  Future<void> _remove(Map<String, dynamic> entry) async {
    final removed = await showDialog<bool>(
      context: context,
      builder: (_) => _RemoveCostDialog(rpc: widget.rpc, entry: entry),
    );
    if (removed == true) {
      await _load();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _entries;
    return Card(
      key: const Key('support-costs'),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Recorded costs', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            const Text(
              'Typed in by an admin. Nothing checks these figures against a '
              'bank statement or an invoice.',
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Text(_error!)
            else if (entries == null)
              const Text('Loading…')
            else if (entries.isEmpty)
              const Text('No cost has been recorded.')
            else
              for (final e in entries)
                Row(
                  key: Key('support-cost-${e['id']}'),
                  children: [
                    Expanded(child: Text(describeOperatingCost(e))),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      tooltip: 'Remove this entry',
                      onPressed: () => _remove(e),
                    ),
                  ],
                ),
            if (entries != null && _total > entries.length)
              Text('Showing the newest ${entries.length} of $_total.'),
            if (_removed > 0)
              Text('Removed entries kept in the record: $_removed'),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('support-add-cost'),
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('Add a cost'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "2026-11 · Domain · USD 12.00 · yearly renewal".
String describeOperatingCost(Map<String, dynamic> e) {
  final category =
      operatingCostCategories['${e['category']}'] ?? '${e['category']}';
  final amount = e['amount_minor'];
  final minor = amount is num ? amount.toInt() : int.tryParse('$amount') ?? 0;
  final note = '${e['note'] ?? ''}'.trim();
  return [
    '${e['month']}',
    category,
    formatMinorAmount(minor, '${e['currency']}'),
    if (note.isNotEmpty) note,
  ].join(' · ');
}

String _serverMessage(Object error, String fallback) =>
    error is PostgrestException && error.message.trim().isNotEmpty
    ? error.message
    : fallback;

class _AddCostDialog extends StatefulWidget {
  const _AddCostDialog({required this.rpc, required this.month});

  final SupportRpc rpc;
  final String month;

  @override
  State<_AddCostDialog> createState() => _AddCostDialogState();
}

class _AddCostDialogState extends State<_AddCostDialog> {
  static final _monthPattern = RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$');
  static final _currencyPattern = RegExp(r'^[A-Za-z]{3}$');

  late final _month = TextEditingController(text: widget.month);
  final _amount = TextEditingController();
  final _currency = TextEditingController(text: 'USD');
  final _note = TextEditingController();
  String _category = 'hosting';
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _month.dispose();
    _amount.dispose();
    _currency.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final month = _month.text.trim();
    final currency = _currency.text.trim();
    if (!_monthPattern.hasMatch(month)) {
      setState(() => _error = 'Write the month like 2026-12.');
      return;
    }
    if (!_currencyPattern.hasMatch(currency)) {
      setState(() => _error = 'Write the currency as three letters, like USD.');
      return;
    }
    final minor = parseMinorAmount(_amount.text, currency);
    if (minor == null) {
      setState(
        () => _error =
            'Write the amount as a plain number above 0, like 12.50. '
            'No commas or currency signs.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.rpc('admin_record_operating_cost', {
        'p_month': month,
        'p_category': _category,
        'p_amount_minor': minor,
        'p_currency': currency.toLowerCase(),
        'p_note': _note.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _serverMessage(e, 'Could not record the cost.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a cost'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('cost-month'),
              controller: _month,
              decoration: const InputDecoration(
                labelText: 'Month the cost belongs to',
                helperText: 'Year and month, like 2026-12',
              ),
            ),
            DropdownButtonFormField<String>(
              key: const Key('cost-category'),
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in operatingCostCategories.entries)
                  DropdownMenuItem(value: c.key, child: Text(c.value)),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            TextField(
              key: const Key('cost-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                helperText: 'Like 12.50',
              ),
            ),
            TextField(
              key: const Key('cost-currency'),
              controller: _currency,
              decoration: const InputDecoration(
                labelText: 'Currency',
                helperText: 'Three letters, like USD',
              ),
            ),
            TextField(
              key: const Key('cost-note'),
              controller: _note,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  key: const Key('cost-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('cost-save'),
          onPressed: _saving ? null : _save,
          child: const Text('Record the cost'),
        ),
      ],
    );
  }
}

class _RemoveCostDialog extends StatefulWidget {
  const _RemoveCostDialog({required this.rpc, required this.entry});

  final SupportRpc rpc;
  final Map<String, dynamic> entry;

  @override
  State<_RemoveCostDialog> createState() => _RemoveCostDialogState();
}

class _RemoveCostDialogState extends State<_RemoveCostDialog> {
  final _reason = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    final reason = _reason.text.trim();
    if (reason.length < 8) {
      setState(() => _error = 'Give a reason of at least 8 characters.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = widget.entry['id'];
      final removed = await widget.rpc('admin_remove_operating_cost', {
        'p_id': id is num ? id.toInt() : int.parse('$id'),
        'p_reason': reason,
      });
      if (!mounted) return;
      if (removed == true) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _saving = false;
          _error = 'That entry is no longer there. Close this and refresh.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _serverMessage(e, 'Could not remove the entry.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Remove this entry?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(describeOperatingCost(widget.entry)),
            const SizedBox(height: 8),
            const Text(
              'The totals stop counting it. The entry and your reason are '
              'kept in the record. It cannot be put back; add it again if '
              'this was a mistake.',
            ),
            TextField(
              key: const Key('cost-remove-reason'),
              controller: _reason,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
            if (_error != null)
              Text(
                _error!,
                key: const Key('cost-remove-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          key: const Key('cost-remove-confirm'),
          onPressed: _saving ? null : _remove,
          child: const Text('Remove'),
        ),
      ],
    );
  }
}
