import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

enum OutsideAssistantProblem {
  /// The sign-in is no longer valid.
  sessionEnded,

  /// The request or approval does not exist, was used, has run out, or belongs
  /// to another account.
  gone,

  /// The sign-in server does not offer this right now.
  unavailable,

  /// The server refused or could not do it. Nothing changed.
  failed,

  /// No usable answer arrived, so whether it happened is not known.
  unconfirmed,
}

class OutsideAssistantException implements Exception {
  const OutsideAssistantException(this.problem);

  final OutsideAssistantProblem problem;

  @override
  String toString() => 'OutsideAssistantException(${problem.name})';
}

/// What an outside assistant asks for. [name] is what it calls itself:
/// nobody has checked it.
class AssistantRequest {
  const AssistantRequest({required this.name, required this.returnTo});

  final String name;
  final Uri returnTo;
}

class ConnectedAssistant {
  const ConnectedAssistant({
    required this.clientId,
    required this.name,
    required this.connectedAt,
  });

  final String clientId;
  final String name;
  final DateTime? connectedAt;
}

/// The consent calls of Supabase Auth's OAuth 2.1 server (MKT-205), which the
/// installed Supabase library does not have. Paths and answers are those of
/// `auth-js` and the Auth server's source, read 2026-12-03.
///
/// This decides nothing about what an assistant may read: the database does
/// (`mcp_personal_call` and the request guard).
class OutsideAssistantService {
  const OutsideAssistantService({
    required this.authUrl,
    required this.apiKey,
    required this.accessToken,
    required this.client,
    this.timeout = const Duration(seconds: 20),
  });

  /// `https://<project>.supabase.co/auth/v1`.
  final String authUrl;
  final String apiKey;

  /// The signed-in person's current token, or null.
  final Future<String?> Function() accessToken;
  final http.Client client;
  final Duration timeout;

  static final _requestId = RegExp(r'^[A-Za-z0-9_-]{8,128}$');

  static bool isRequestId(String? value) =>
      value != null && _requestId.hasMatch(value);

  /// Reads the request. This ties it to the signed-in account, so it must not
  /// be called for a guest. Returns an [AssistantRequest] to decide on, or the
  /// address to go back to when this account approved the assistant before.
  Future<Object> readRequest(String requestId) async {
    final answer = await _call('GET', '/oauth/authorizations/$requestId');
    if (answer is Map) {
      if (answer['redirect_url'] != null) return _returnUri(answer);
      final client = answer['client'];
      final returnTo = parseReturnUri(answer['redirect_uri']);
      if (client is Map && returnTo != null) {
        return AssistantRequest(
          name: assistantName(client['name']),
          returnTo: returnTo,
        );
      }
    }
    throw const OutsideAssistantException(OutsideAssistantProblem.failed);
  }

  /// Approves or refuses, and returns the address to go back to.
  Future<Uri> decide(String requestId, {required bool approve}) async {
    final answer = await _call(
      'POST',
      '/oauth/authorizations/$requestId/consent',
      body: {'action': approve ? 'approve' : 'deny'},
    );
    return _returnUri(answer);
  }

  Future<List<ConnectedAssistant>> listConnected() async {
    final answer = await _call('GET', '/user/oauth/grants');
    if (answer is! List) {
      throw const OutsideAssistantException(OutsideAssistantProblem.failed);
    }
    return [
      for (final grant in answer)
        if (grant is Map && grant['client'] is Map)
          ConnectedAssistant(
            clientId: '${(grant['client'] as Map)['id']}',
            name: assistantName((grant['client'] as Map)['name']),
            connectedAt: DateTime.tryParse('${grant['granted_at']}'),
          ),
    ];
  }

  /// Ends the approval. One that is already gone counts as done.
  Future<void> disconnect(String clientId) async {
    try {
      await _call(
        'DELETE',
        '/user/oauth/grants?client_id=${Uri.encodeQueryComponent(clientId)}',
      );
    } on OutsideAssistantException catch (error) {
      if (error.problem != OutsideAssistantProblem.gone) rethrow;
    }
  }

  Uri _returnUri(Object? answer) {
    final uri = parseReturnUri(answer is Map ? answer['redirect_url'] : null);
    if (uri == null) {
      throw const OutsideAssistantException(OutsideAssistantProblem.unconfirmed);
    }
    return uri;
  }

  Future<Object?> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final token = await accessToken();
    if (token == null) {
      throw const OutsideAssistantException(
        OutsideAssistantProblem.sessionEnded,
      );
    }
    final request = http.Request(method, Uri.parse('$authUrl$path'))
      ..headers.addAll({
        'apikey': apiKey,
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);

    final int status;
    final String text;
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
      status = response.statusCode;
      text = response.body;
    } catch (_) {
      throw const OutsideAssistantException(OutsideAssistantProblem.unconfirmed);
    }

    Object? answer;
    try {
      answer = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      answer = null;
    }
    if (status >= 200 && status < 300) return answer;
    throw OutsideAssistantException(
      answer is Map
          ? problemFor(status, '${answer['error_code']}', '${answer['msg']}')
          : problemFor(status),
    );
  }

  static OutsideAssistantProblem problemFor(
    int status, [
    String code = '',
    String message = '',
  ]) {
    // The second is a server set up for another site address than this one.
    if (code == 'feature_disabled' || message.contains('request origin')) {
      return OutsideAssistantProblem.unavailable;
    }
    if (status == 401 || status == 403) {
      return OutsideAssistantProblem.sessionEnded;
    }
    if (code == 'oauth_authorization_not_found' ||
        code == 'oauth_consent_not_found') {
      return OutsideAssistantProblem.gone;
    }
    // Auth answers 400 validation_failed for a request already decided.
    if (status == 400) return OutsideAssistantProblem.gone;
    // A 404 without a code is an Auth server that has no such address.
    if (status == 404) return OutsideAssistantProblem.unavailable;
    return status < 500
        ? OutsideAssistantProblem.failed
        : OutsideAssistantProblem.unconfirmed;
  }
}

/// The name an assistant gave itself, made safe to show: no control or
/// direction-changing characters, one line, at most 60 characters.
String assistantName(Object? value) {
  final clean = (value is String ? value : '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\p{C}', unicode: true), '')
      .trim();
  if (clean.isEmpty) return 'An assistant without a name';
  final runes = clean.runes.toList();
  return runes.length <= 60
      ? clean
      : '${String.fromCharCodes(runes.take(60)).trimRight()}…';
}

const _loopback = {'localhost', '127.0.0.1', '::1'};

/// An address a person may be sent back to: a secure page, a program on this
/// computer, or an app's own link type. Never one that runs in this page.
Uri? parseReturnUri(Object? value) {
  final uri = value is String ? Uri.tryParse(value) : null;
  if (uri == null || uri.userInfo.isNotEmpty) return null;
  switch (uri.scheme) {
    case 'https':
      return uri.host.isEmpty ? null : uri;
    case 'http':
      return _loopback.contains(uri.host) ? uri : null;
    case '' ||
        'javascript' ||
        'data' ||
        'vbscript' ||
        'file' ||
        'blob' ||
        'filesystem' ||
        'about' ||
        'view-source' ||
        'ws' ||
        'wss' ||
        'ftp':
      return null;
    default:
      return uri;
  }
}

/// Where [uri] leads, in words.
String describeReturn(Uri uri) => switch (uri.scheme) {
  'https' => uri.host,
  'http' => 'a program on this computer',
  _ => 'an app on this device (${uri.scheme})',
};
