import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/put_to_use/learned_item.dart';

/// Where "What I've learned" is kept: the account of a signed-in learner
/// ([AccountLearnedItemStore]), or this browser for a guest
/// ([DeviceLearnedItemStore]).
abstract class LearnedItemStore {
  Future<List<LearnedItem>> list();

  /// Adds [item] (empty id) or replaces the one with its id. Returns the id.
  Future<String> save(LearnedItem item);

  Future<void> delete(String id);
}

/// `public.learner_learned_items`, read under RLS (own rows only) and
/// written through `save_learned_item` / `delete_learned_item`, which need a
/// signed-in account and the switch (migration 20261213370000).
class AccountLearnedItemStore implements LearnedItemStore {
  AccountLearnedItemStore({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<List<LearnedItem>> list() async {
    final rows = await _db
        .from('learner_learned_items')
        .select('id, title, kind, place, finished_on, status')
        // postgrest-dart's order() is descending unless told otherwise.
        .order('created_at', ascending: true);
    return [
      for (final r in rows)
        if (LearnedItem.fromJson(r) case final item?) item,
    ];
  }

  @override
  Future<String> save(LearnedItem item) async {
    final json = item.toJson();
    final id = await _db.rpc(
      'save_learned_item',
      params: {
        'p_title': item.title.trim(),
        'p_kind': item.kind.wire,
        'p_place': json['place'],
        'p_finished_on': json['finished_on'],
        'p_status': item.status.wire,
        'p_id': item.id.isEmpty ? null : item.id,
      },
    );
    return '$id';
  }

  @override
  Future<void> delete(String id) =>
      _db.rpc('delete_learned_item', params: {'p_id': id});
}

/// A guest's list, in this browser only: one SharedPreferences key per
/// owner. [keyPrefix] is listed in `LocalAccountData`, so deleting an account
/// removes it.
class DeviceLearnedItemStore implements LearnedItemStore {
  DeviceLearnedItemStore(this.owner, {SharedPreferences? prefs})
    : _prefs = prefs;

  static const keyPrefix = 'learned_items_v1.';

  final String owner;
  final SharedPreferences? _prefs;
  static final _random = Random();

  static String storageKey(String owner) => '$keyPrefix$owner';

  Future<SharedPreferences> _get() async =>
      _prefs ?? await SharedPreferences.getInstance();

  @override
  Future<List<LearnedItem>> list() async {
    try {
      final raw = (await _get()).getString(storageKey(owner));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final r in decoded)
          if (LearnedItem.fromJson(r) case final item?) item,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _write(List<LearnedItem> items) async {
    final prefs = await _get();
    if (items.isEmpty) {
      await prefs.remove(storageKey(owner));
    } else {
      await prefs.setString(
        storageKey(owner),
        jsonEncode([for (final i in items) i.toJson()]),
      );
    }
  }

  @override
  Future<String> save(LearnedItem item) async {
    final items = [...await list()];
    if (item.id.isNotEmpty) {
      final at = items.indexWhere((i) => i.id == item.id);
      if (at < 0) throw StateError('item_not_found');
      items[at] = item;
      await _write(items);
      return item.id;
    }
    if (items.length >= LearnedItem.maxItems) throw StateError('item_limit');
    // The bound is a literal: `1 << 32` is 0 when compiled for the web.
    final id =
        'local-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(0x7fffffff)}';
    items.add(item.copyWith(id: id));
    await _write(items);
    return id;
  }

  @override
  Future<void> delete(String id) async {
    final items = [...await list()]..removeWhere((i) => i.id == id);
    await _write(items);
  }
}
