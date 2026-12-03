import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A fake SupabaseClient for testing that supports basic query operations
/// This allows testing service behavior with controlled test data
class FakeSupabaseClient implements SupabaseClient {
  FakeSupabaseClient({User? currentUser})
    : _auth = FakeGoTrueClient(currentUser);

  /// Data to return for queries, keyed by table name
  final Map<String, List<Map<String, dynamic>>> _tableData = {};

  /// Track inserted data for verification
  final List<Map<String, dynamic>> insertedRecords = [];

  /// Track deleted IDs for verification
  final List<String> deletedIds = [];

  /// Set test data for a specific table
  void setTableData(String table, List<Map<String, dynamic>> data) {
    _tableData[table] = data;
  }

  /// Clear all test data
  void clearData() {
    _tableData.clear();
    insertedRecords.clear();
    deletedIds.clear();
  }

  @override
  SupabaseQueryBuilder from(String table) {
    return FakeSupabaseQueryBuilder(
      tableName: table,
      tableData: _tableData[table] ?? [],
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
    );
  }

  /// Fake auth with no active session (currentUser == null) by default.
  final FakeGoTrueClient _auth;

  @override
  FakeGoTrueClient get auth => _auth;

  /// Optional handler for rpc calls
  dynamic Function(String fn, {Map<String, dynamic>? params})? rpcHandler;

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get,
  }) {
    if (rpcHandler != null) {
      final res = rpcHandler!(fn, params: params);
      return FakeRpcFilterBuilder<T>(res);
    }
    return FakeRpcFilterBuilder<T>(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FakeSupabaseClient - method ${invocation.memberName} not implemented',
    );
  }
}

class FakeRpcFilterBuilder<T> implements PostgrestFilterBuilder<T> {
  final dynamic _value;
  FakeRpcFilterBuilder(this._value);

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) {
    return Future.value(_value as T).then(onValue, onError: onError);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => this;
}

/// A fake GoTrueClient exposing a null current session/user for tests.
class FakeGoTrueClient implements GoTrueClient {
  FakeGoTrueClient(this.currentUser);

  @override
  User? currentUser;

  @override
  Session? get currentSession => null;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FakeGoTrueClient - method ${invocation.memberName} not implemented',
    );
  }
}

/// A fake query builder that mimics Supabase's fluent API
class FakeSupabaseQueryBuilder implements SupabaseQueryBuilder {
  final String tableName;
  final List<Map<String, dynamic>> tableData;
  final List<Map<String, dynamic>> insertedRecords;
  final List<String> deletedIds;

  FakeSupabaseQueryBuilder({
    required this.tableName,
    required this.tableData,
    required this.insertedRecords,
    required this.deletedIds,
  });

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) {
    return FakePostgrestFilterBuilder(
      data: List.from(tableData),
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
    );
  }

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> insert(
    Object values, {
    bool defaultToNull = true,
  }) {
    final List<Map<String, dynamic>> records;
    if (values is Map<String, dynamic>) {
      final record = Map<String, dynamic>.from(values);
      record.putIfAbsent('id', () => 'fake-id-${insertedRecords.length + 1}');
      record.putIfAbsent('created_at', () => '2026-09-29T00:00:00Z');
      record.putIfAbsent('updated_at', () => '2026-09-29T00:00:00Z');
      records = [record];
    } else if (values is List) {
      records = values.map((v) {
        final r = Map<String, dynamic>.from(v as Map);
        r.putIfAbsent('id', () => 'fake-id-${insertedRecords.length + 1}');
        r.putIfAbsent('created_at', () => '2026-09-29T00:00:00Z');
        r.putIfAbsent('updated_at', () => '2026-09-29T00:00:00Z');
        return r;
      }).toList();
    } else {
      records = [];
    }
    insertedRecords.addAll(records);
    return FakePostgrestFilterBuilder(
      data: records,
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
      isInsert: true,
    );
  }

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> upsert(
    Object values, {
    String? onConflict,
    bool ignoreDuplicates = false,
    bool defaultToNull = true,
  }) {
    final List<Map<String, dynamic>> records;
    if (values is Map<String, dynamic>) {
      final record = Map<String, dynamic>.from(values);
      record.putIfAbsent('id', () => 'fake-id-${insertedRecords.length + 1}');
      records = [record];
    } else if (values is List) {
      records = values.map((v) {
        final r = Map<String, dynamic>.from(v as Map);
        r.putIfAbsent('id', () => 'fake-id-${insertedRecords.length + 1}');
        return r;
      }).toList();
    } else {
      records = [];
    }
    insertedRecords.addAll(records);
    return FakePostgrestFilterBuilder(
      data: records,
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
      isInsert: true,
    );
  }

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> delete() {
    return FakePostgrestFilterBuilder(
      data: List.from(tableData),
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
      isDelete: true,
    );
  }

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> update(Map values) {
    final updatedData = tableData.map((row) {
      final updatedRow = Map<String, dynamic>.from(row);
      values.forEach((k, v) => updatedRow[k.toString()] = v);
      return updatedRow;
    }).toList();
    for (int i = 0; i < tableData.length; i++) {
      values.forEach((k, v) => tableData[i][k.toString()] = v);
    }
    return FakePostgrestFilterBuilder(
      data: updatedData,
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FakeSupabaseQueryBuilder - method ${invocation.memberName} not implemented',
    );
  }
}

/// A fake filter builder that supports eq(), single(), and other common operations
// ignore: must_be_immutable
class FakePostgrestFilterBuilder<T> implements PostgrestFilterBuilder<T> {
  List<Map<String, dynamic>> data;
  final List<Map<String, dynamic>> insertedRecords;
  final List<String> deletedIds;
  final bool isInsert;
  final bool isDelete;
  String? filterColumn;
  dynamic filterValue;

  FakePostgrestFilterBuilder({
    required this.data,
    required this.insertedRecords,
    required this.deletedIds,
    this.isInsert = false,
    this.isDelete = false,
  });

  @override
  PostgrestFilterBuilder<T> eq(String column, Object value) {
    filterColumn = column;
    filterValue = value;

    if (isDelete) {
      deletedIds.add(value.toString());
    }

    // Filter the data
    data = data.where((row) => row[column] == value).toList();

    return this;
  }

  @override
  PostgrestFilterBuilder<T> inFilter(String column, List values) {
    data = data.where((row) => values.contains(row[column])).toList();
    return this;
  }

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) {
    return FakePostgrestFilterBuilder(
      data: data,
      insertedRecords: insertedRecords,
      deletedIds: deletedIds,
      isInsert: isInsert,
      isDelete: isDelete,
    );
  }

  @override
  PostgrestTransformBuilder<Map<String, dynamic>> single() {
    return FakeSingleBuilder(data: data.isNotEmpty ? data.first : null);
  }

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() {
    return FakeMaybeSingleBuilder(data: data.isNotEmpty ? data.first : null);
  }

  @override
  PostgrestFilterBuilder<T> or(String filters, {dynamic referencedTable}) {
    return this;
  }

  @override
  PostgrestTransformBuilder<T> order(
    String column, {
    // Like postgrest-dart: descending unless the caller says otherwise.
    bool ascending = false,
    bool nullsFirst = false,
    dynamic referencedTable,
  }) {
    return FakeListTransformBuilder<T>(
      data: data as T,
    ).order(column, ascending: ascending, nullsFirst: nullsFirst);
  }

  @override
  PostgrestTransformBuilder<T> limit(int count, {dynamic referencedTable}) {
    if (data.length > count) {
      data = data.sublist(0, count);
    }
    return FakeListTransformBuilder(data: data as T);
  }

  // Make this awaitable - returns the filtered data
  @override
  Future<R> then<R>(FutureOr<R> Function(T) onValue, {Function? onError}) {
    if (isDelete) {
      // Delete returns empty list
      return Future.value(<Map<String, dynamic>>[] as T).then(onValue);
    }
    return Future.value(data as T).then(onValue);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    // For filter methods not explicitly implemented, return this for chaining
    return this;
  }
}

/// A fake transform builder for single() results that works with await
class FakeSingleBuilder
    implements PostgrestTransformBuilder<Map<String, dynamic>> {
  final Map<String, dynamic>? data;
  final Future<Map<String, dynamic>> _future;

  FakeSingleBuilder({this.data})
    : _future = data != null
          ? Future.value(data)
          : Future.error(
              PostgrestException(message: 'Row not found', code: 'PGRST116'),
            );

  @override
  Future<R> then<R>(
    FutureOr<R> Function(Map<String, dynamic>) onValue, {
    Function? onError,
  }) {
    return _future.then(onValue, onError: onError);
  }

  @override
  Stream<Map<String, dynamic>> asStream() => _future.asStream();

  @override
  Future<Map<String, dynamic>> catchError(
    Function onError, {
    bool Function(Object)? test,
  }) {
    return _future.catchError(onError, test: test);
  }

  @override
  Future<Map<String, dynamic>> whenComplete(FutureOr<void> Function() action) {
    return _future.whenComplete(action);
  }

  @override
  Future<Map<String, dynamic>> timeout(
    Duration timeLimit, {
    FutureOr<Map<String, dynamic>> Function()? onTimeout,
  }) {
    return _future.timeout(timeLimit, onTimeout: onTimeout);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FakeSingleBuilder - method ${invocation.memberName} not implemented',
    );
  }
}

/// A fake transform builder for maybeSingle() results
class FakeMaybeSingleBuilder
    implements PostgrestTransformBuilder<Map<String, dynamic>?> {
  final Map<String, dynamic>? data;

  FakeMaybeSingleBuilder({this.data});

  @override
  Future<R> then<R>(
    FutureOr<R> Function(Map<String, dynamic>?) onValue, {
    Function? onError,
  }) {
    return Future.value(data).then(onValue);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FakeMaybeSingleBuilder - method ${invocation.memberName} not implemented',
    );
  }
}

/// A fake transform builder for list results
class FakeListTransformBuilder<T> implements PostgrestTransformBuilder<T> {
  final T data;

  /// Sort keys so far; a later `order` call only breaks ties of earlier ones.
  final List<({String column, bool ascending, bool nullsFirst})> _orders;

  FakeListTransformBuilder({
    required this.data,
    List<({String column, bool ascending, bool nullsFirst})> orders = const [],
  }) : _orders = orders;

  @override
  Future<R> then<R>(FutureOr<R> Function(T) onValue, {Function? onError}) {
    return Future.value(data).then(onValue);
  }

  @override
  PostgrestTransformBuilder<T> order(
    String column, {
    // Like postgrest-dart: descending unless the caller says otherwise.
    bool ascending = false,
    bool nullsFirst = false,
    dynamic referencedTable,
  }) {
    final rows = data;
    if (rows is! List<Map<String, dynamic>>) return this;
    final orders = [
      ..._orders,
      (column: column, ascending: ascending, nullsFirst: nullsFirst),
    ];
    final sorted = rows.indexed.toList()
      ..sort((a, b) {
        for (final o in orders) {
          final x = a.$2[o.column];
          final y = b.$2[o.column];
          if (x == null && y == null) continue;
          if (x == null) return o.nullsFirst ? -1 : 1;
          if (y == null) return o.nullsFirst ? 1 : -1;
          final c = x is bool
              ? (x ? 1 : 0).compareTo(y == true ? 1 : 0)
              : Comparable.compare(x as Comparable, y as Comparable);
          if (c != 0) return o.ascending ? c : -c;
        }
        return a.$1.compareTo(b.$1);
      });
    return FakeListTransformBuilder<T>(
      data: [for (final (_, row) in sorted) row] as T,
      orders: orders,
    );
  }

  @override
  PostgrestTransformBuilder<T> limit(int count, {dynamic referencedTable}) {
    final list = data;
    if (list is List && list.length > count) {
      return FakeListTransformBuilder(
        data: list.sublist(0, count < 0 ? 0 : count) as T,
      );
    }
    return this;
  }

  @override
  PostgrestTransformBuilder<T> range(
    int from,
    int to, {
    dynamic referencedTable,
  }) {
    final list = data;
    if (list is List) {
      final start = from < 0 ? 0 : from;
      if (start >= list.length) {
        return FakeListTransformBuilder(data: <Map<String, dynamic>>[] as T);
      }
      final end = (to + 1) > list.length ? list.length : (to + 1);
      return FakeListTransformBuilder(
        data: list.sublist(start, end < start ? start : end) as T,
      );
    }
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FakeListTransformBuilder - method ${invocation.memberName} not implemented',
    );
  }
}
