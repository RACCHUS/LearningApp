import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/pathways/pay_and_demand.dart';

/// Reads typical pay and job openings (`get_pay_and_demand`, migration
/// 20261213600000). The read returns nothing while `content.pay_and_demand`
/// is off, and no pay for a stated age under 18.
///
/// Job lists ask for one job per row: lookups made in the same frame go to
/// the server together, at most [maxBatch] codes per call, and each job is
/// asked once.
class PayAndDemandService {
  PayAndDemandService({
    SupabaseClient? client,
    Future<PayPage> Function(List<String> codes)? fetch,
  }) : _client = client,
       _fetchOverride = fetch;

  static const maxBatch = 50;

  final SupabaseClient? _client;
  final Future<PayPage> Function(List<String> codes)? _fetchOverride;
  final Map<String, Future<PayFacts>> _cache = {};
  final Map<String, Completer<PayFacts>> _pending = {};
  bool _scheduled = false;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  Future<PayPage> fetch(List<String> codes) async {
    final override = _fetchOverride;
    if (override != null) return override(codes);
    final json = await _db.rpc(
      'get_pay_and_demand',
      params: {'p_codes': codes},
    );
    return PayPage.fromJson(json);
  }

  /// The facts for one job (SOC or O*NET-SOC code).
  Future<PayFacts> lookup(String code) {
    final soc = PayFacts.socOf(code);
    return _cache.putIfAbsent(soc, () {
      final completer = Completer<PayFacts>();
      _pending[soc] = completer;
      if (!_scheduled) {
        _scheduled = true;
        Timer.run(_flush);
      }
      return completer.future;
    });
  }

  Future<void> _flush() async {
    _scheduled = false;
    final batch = Map.of(_pending);
    _pending.clear();
    final codes = batch.keys.toList()..sort();
    for (var start = 0; start < codes.length; start += maxBatch) {
      final chunk = codes.sublist(
        start,
        (start + maxBatch).clamp(0, codes.length),
      );
      try {
        final page = await fetch(chunk);
        for (final code in chunk) {
          batch[code]!.complete(page.factsFor(code));
        }
      } catch (error, stack) {
        for (final code in chunk) {
          // Asked again on the next look, not stuck on the failure.
          _cache.remove(code);
          batch[code]!.completeError(error, stack);
        }
      }
    }
  }
}
