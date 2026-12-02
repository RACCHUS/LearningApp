// MKT-205: free AI generation refuses a token issued to an outside client,
// and lets every ordinary session through to the usual checks.
import { assertEquals } from 'jsr:@std/assert@1';
import { isOutsideClientToken } from './outside_client.ts';

function token(payload: unknown): string {
  const part = (value: unknown) =>
    btoa(String.fromCharCode(...new TextEncoder().encode(JSON.stringify(value))))
      .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  return `${part({ alg: 'ES256', typ: 'JWT' })}.${part(payload)}.c2lnbmF0dXJl`;
}

const session = { sub: 'ac207000-0000-4000-8000-000000000001', role: 'authenticated' };

Deno.test('a token that names an OAuth client is an outside client', () => {
  const claims = { ...session, client_id: 'ac207000-0000-4000-8000-0000000000a1' };
  assertEquals(isOutsideClientToken(`Bearer ${token(claims)}`), true);
  assertEquals(isOutsideClientToken(`bearer   ${token(claims)}  `), true);
});

Deno.test('a client_id of any other type or value is an outside client', () => {
  for (const clientId of [7, true, false, {}, [], ' ']) {
    assertEquals(isOutsideClientToken(`Bearer ${token({ ...session, client_id: clientId })}`), true);
  }
});

Deno.test('app sessions and guests are not outside clients', () => {
  assertEquals(isOutsideClientToken(`Bearer ${token(session)}`), false);
  assertEquals(isOutsideClientToken(`Bearer ${token({ ...session, is_anonymous: true })}`), false);
  assertEquals(isOutsideClientToken(`Bearer ${token({ ...session, client_id: null })}`), false);
  assertEquals(isOutsideClientToken(`Bearer ${token({ ...session, client_id: '' })}`), false);
});

Deno.test('a client_id in metadata, or text that only mentions it, does not count', () => {
  const claims = {
    ...session,
    email: 'client_id@example.invalid',
    user_metadata: { client_id: 'x', name: 'Zoë ✓' },
    app_metadata: { client_id: 'y' },
  };
  assertEquals(isOutsideClientToken(`Bearer ${token(claims)}`), false);
});

Deno.test('anything that is not a readable token is left to the sign-in check', () => {
  for (const header of [null, undefined, '', 'Bearer', 'Bearer abc', 'Bearer a.b.c', 'Basic abc',
    `Bearer ${token('text')}`, `Bearer ${token([1])}`, `Bearer ${token(null)}`]) {
    assertEquals(isOutsideClientToken(header), false);
  }
});
