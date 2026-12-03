import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learning_pwa/services/account/outside_assistant_service.dart';

const _id = 'abcdefghijklmnopqrstuvwxyz012345';

void main() {
  late List<http.Request> sent;

  OutsideAssistantService service(
    FutureOr<http.Response> Function(http.Request) answer, {
    String? token = 'learner-token',
    Duration timeout = const Duration(seconds: 5),
  }) {
    sent = [];
    return OutsideAssistantService(
      authUrl: 'https://project.example/auth/v1',
      apiKey: 'public-key',
      accessToken: () async => token,
      timeout: timeout,
      client: MockClient((request) async {
        sent.add(request);
        return answer(request);
      }),
    );
  }

  http.Response json(Object? body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);

  Matcher fails(OutsideAssistantProblem problem) => throwsA(
    isA<OutsideAssistantException>().having((e) => e.problem, 'problem', problem),
  );

  test('reads a request with the person’s own token', () async {
    final answer = await service(
      (_) => json({
        'authorization_id': _id,
        'redirect_uri': 'https://assistant.example/callback',
        'client': {'id': 'c1', 'name': 'Helper', 'logo_uri': 'https://x/y.png'},
        'user': {'id': 'u1', 'email': 'learner@example.invalid'},
        'scope': 'email',
      }),
    ).readRequest(_id);

    expect(sent.single.method, 'GET');
    expect(
      '${sent.single.url}',
      'https://project.example/auth/v1/oauth/authorizations/$_id',
    );
    expect(sent.single.headers['Authorization'], 'Bearer learner-token');
    expect(sent.single.headers['apikey'], 'public-key');
    expect((answer as AssistantRequest).name, 'Helper');
    expect(answer.returnTo.host, 'assistant.example');
  });

  test('an assistant approved before comes back as an address', () async {
    final answer = await service(
      (_) => json({'redirect_url': 'https://assistant.example/cb?code=1'}),
    ).readRequest(_id);
    expect(answer, Uri.parse('https://assistant.example/cb?code=1'));
  });

  for (final (approve, action) in [(true, 'approve'), (false, 'deny')]) {
    test('$action is sent as one decision', () async {
      final uri = await service(
        (_) => json({'redirect_url': 'http://localhost:4000/cb?x=1'}),
      ).decide(_id, approve: approve);
      expect(sent.single.method, 'POST');
      expect(sent.single.url.path, endsWith('/oauth/authorizations/$_id/consent'));
      expect(jsonDecode(sent.single.body), {'action': action});
      expect('$uri', 'http://localhost:4000/cb?x=1');
    });
  }

  test('lists approvals and drops what it cannot read', () async {
    final found = await service(
      (_) => json([
        {
          'client': {'id': 'c1', 'name': 'Helper'},
          'scopes': ['email'],
          'granted_at': '2026-12-03T10:00:00Z',
        },
        {'client': null},
        'noise',
      ]),
    ).listConnected();
    expect(found.single.clientId, 'c1');
    expect(found.single.connectedAt, DateTime.utc(2026, 12, 3, 10));
  });

  test('disconnects by client; one already gone counts as done', () async {
    await service((_) => http.Response('', 204)).disconnect('a b&c');
    expect(sent.single.method, 'DELETE');
    expect(sent.single.url.queryParameters, {'client_id': 'a b&c'});

    await service(
      (_) => json({'error_code': 'oauth_consent_not_found'}, 404),
    ).disconnect('c1');
    await expectLater(
      service((_) => json({'msg': 'no'}, 500)).disconnect('c1'),
      fails(OutsideAssistantProblem.unconfirmed),
    );
  });

  test('without a token nothing is sent', () async {
    await expectLater(
      service((_) => json({}), token: null).readRequest(_id),
      fails(OutsideAssistantProblem.sessionEnded),
    );
    expect(sent, isEmpty);
  });

  test('a lost or late answer is not reported as a refusal', () async {
    await expectLater(
      service((_) => throw http.ClientException('offline')).decide(
        _id,
        approve: true,
      ),
      fails(OutsideAssistantProblem.unconfirmed),
    );
    await expectLater(
      service(
        (_) => Completer<http.Response>().future,
        timeout: const Duration(milliseconds: 10),
      ).decide(_id, approve: true),
      fails(OutsideAssistantProblem.unconfirmed),
    );
    // Approved, but with an address this page must not open.
    await expectLater(
      service(
        (_) => json({'redirect_url': 'javascript:alert(1)'}),
      ).decide(_id, approve: true),
      fails(OutsideAssistantProblem.unconfirmed),
    );
  });

  test('reads the server’s refusals', () {
    OutsideAssistantProblem of(int status, [String code = '', String msg = '']) =>
        OutsideAssistantService.problemFor(status, code, msg);
    expect(of(401), OutsideAssistantProblem.sessionEnded);
    expect(of(403, 'bad_jwt'), OutsideAssistantProblem.sessionEnded);
    expect(
      of(404, 'oauth_authorization_not_found'),
      OutsideAssistantProblem.gone,
    );
    expect(of(400, 'validation_failed'), OutsideAssistantProblem.gone);
    expect(
      of(400, 'validation_failed', 'unauthorized request origin'),
      OutsideAssistantProblem.unavailable,
    );
    expect(of(404, 'feature_disabled'), OutsideAssistantProblem.unavailable);
    expect(of(404), OutsideAssistantProblem.unavailable);
    expect(of(429), OutsideAssistantProblem.failed);
    expect(of(502), OutsideAssistantProblem.unconfirmed);
  });

  test('a request id is letters, digits, - and _ only', () {
    expect(OutsideAssistantService.isRequestId(_id), isTrue);
    for (final bad in [null, '', 'short', '../user', 'a/b/c/d/e/f', 'x' * 129]) {
      expect(OutsideAssistantService.isRequestId(bad), isFalse, reason: '$bad');
    }
  });

  test('a name cannot hide or reorder text, and is cut', () {
    expect(assistantName('  Study\n\thelper '), 'Study helper');
    expect(assistantName('Safe\u202Egnp.exe\u0000\u200B'), 'Safegnp.exe');
    expect(assistantName('a' * 80), '${'a' * 60}…');
    expect(assistantName('📚' * 80), '${'📚' * 60}…');
    for (final empty in [null, 7, '', ' \u200B ']) {
      expect(assistantName(empty), 'An assistant without a name');
    }
  });

  test('only addresses that leave this page are accepted', () {
    for (final good in [
      'https://claude.example/cb?code=1&state=2',
      'http://localhost:33418/callback',
      'http://127.0.0.1:8080/cb',
      'http://[::1]:8080/cb',
      'cursor://anysphere.example/oauth?code=1',
    ]) {
      expect(parseReturnUri(good), Uri.parse(good), reason: good);
    }
    for (final bad in [
      null,
      '',
      '/relative',
      'http://assistant.example/cb',
      'https://user:pass@assistant.example/',
      'https:///cb',
      'javascript:alert(1)',
      'JavaScript:alert(1)',
      'data:text/html,x',
      'blob:https://x/y',
      'file:///etc/hosts',
    ]) {
      expect(parseReturnUri(bad), isNull, reason: '$bad');
    }
    expect(describeReturn(Uri.parse('https://a.example/x')), 'a.example');
    expect(
      describeReturn(Uri.parse('http://localhost:1/x')),
      'a program on this computer',
    );
    expect(
      describeReturn(Uri.parse('cursor://x/y')),
      'an app on this device (cursor)',
    );
  });
}
