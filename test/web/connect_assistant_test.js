// Deno tests for web/connect-assistant.html (MKT-205), the page Supabase's
// sign-in server sends people to. It must only pass the request id on.
// Run: deno test --allow-read test/web/connect_assistant_test.js
import { assertEquals } from 'jsr:@std/assert@1';

const html = await Deno.readTextFile(new URL('../../web/connect-assistant.html', import.meta.url));
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);

function forward(search) {
  assertEquals(scripts.length, 1);
  const went = [];
  new Function('location', scripts[0])({ search, replace: (to) => went.push(to) });
  assertEquals(went.length, 1);
  // The app lives at the root, so the address must stay inside it.
  const url = new URL(went[0], 'https://learningapp.example/connect-assistant.html');
  assertEquals(url.origin + url.pathname + url.search, 'https://learningapp.example/');
  return url.hash;
}

Deno.test('the request id moves behind the # and nothing else does', () => {
  assertEquals(
    forward('?authorization_id=abc_DEF-12345678&next=https://evil.example'),
    '#/connect-assistant?authorization_id=abc_DEF-12345678',
  );
});

Deno.test('an id that is missing or is not an id is dropped', () => {
  for (
    const search of [
      '',
      '?authorization_id=',
      '?authorization_id=short',
      '?authorization_id=' + 'a'.repeat(129),
      '?authorization_id=' + encodeURIComponent('abcdefgh/../../settings'),
      '?authorization_id=' + encodeURIComponent('abcdefgh&x=1#/admin'),
      '?authorization_id=' + encodeURIComponent('abcdefgh\n'),
    ]
  ) {
    assertEquals(forward(search), '#/connect-assistant', search);
  }
});

Deno.test('it loads nothing from anywhere and sends no referrer', () => {
  assertEquals(/\b(src|action)=|https?:\/\//.test(html), false);
  assertEquals(html.includes('<meta name="referrer" content="no-referrer">'), true);
});
