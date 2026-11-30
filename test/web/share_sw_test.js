// Deno tests for web/share_sw.js (share target for the outside-study companion).
// Run: deno test --allow-read test/web/share_sw_test.js
//
// The worker is a classic script, so it is loaded into a fake `self` that
// records event listeners. Requests are real Request objects.
import { assert, assertEquals } from 'jsr:@std/assert@1';

const ORIGIN = 'https://learningapp.example';
const source = await Deno.readTextFile(new URL('../../web/share_sw.js', import.meta.url));

function loadWorker() {
  const listeners = {};
  const self = {
    location: new URL(`${ORIGIN}/share_sw.js`),
    addEventListener: (type, fn) => { listeners[type] = fn; },
    skipWaiting: () => {},
    clients: { claim: () => Promise.resolve() },
  };
  new Function('self', source)(self);
  // Returns the Location the worker redirects to, or null when it leaves
  // the request alone.
  const handle = async (request) => {
    let answer = null;
    listeners.fetch({ request, respondWith: (p) => { answer = p; } });
    if (answer === null) return null;
    const response = await answer;
    assertEquals(response.status, 303);
    return response.headers.get('location');
  };
  return { handle, listeners };
}

function share(fields) {
  return new Request(`${ORIGIN}/share/`, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(fields).toString(),
  });
}

function parts(location) {
  const url = new URL(location);
  assertEquals(url.origin, ORIGIN);
  assertEquals(url.pathname, '/');
  assertEquals(url.search, '', 'nothing shared may sit in the part of the address a server sees');
  const [route, query = ''] = url.hash.slice(1).split('?');
  return { route, query: new URLSearchParams(query) };
}

Deno.test('a shared link and title go to the add form inside the fragment', async () => {
  const { handle } = loadWorker();
  const { route, query } = parts(await handle(share({ title: 'Algebra course', url: 'https://example.org/c?x=1&y=2' })));
  assertEquals(route, '/add-resource');
  assertEquals(query.get('url'), 'https://example.org/c?x=1&y=2');
  assertEquals(query.get('title'), 'Algebra course');
});

Deno.test('a link shared inside the text is found, and the rest becomes the name', async () => {
  const { handle } = loadWorker();
  const { query } = parts(await handle(share({ text: 'Exponents   explained https://youtu.be/abc123.' })));
  assertEquals(query.get('url'), 'https://youtu.be/abc123');
  assertEquals(query.get('title'), 'Exponents explained');
});

Deno.test('only an https link is passed on', async () => {
  const { handle } = loadWorker();
  for (const url of ['http://example.org/x', 'javascript:alert(1)', 'file:///etc/passwd', 'not a link']) {
    const { route, query } = parts(await handle(share({ title: 'T', url })));
    assertEquals(route, '/add-resource');
    assertEquals(query.get('url'), null, url);
    assertEquals(query.get('title'), 'T');
  }
});

Deno.test('a long name is cut and a very long link is dropped', async () => {
  const { handle } = loadWorker();
  const { query } = parts(await handle(share({ title: 'x'.repeat(500), url: 'https://example.org/' + 'a'.repeat(3000) })));
  assertEquals(query.get('title').length, 200);
  assertEquals(query.get('url'), null);
});

Deno.test('an empty or unreadable share still opens the form', async () => {
  const { handle } = loadWorker();
  assertEquals(parts(await handle(share({}))).route, '/add-resource');
  const broken = new Request(`${ORIGIN}/share/`, { method: 'POST', headers: { 'content-type': 'multipart/form-data' }, body: 'x' });
  const { route, query } = parts(await handle(broken));
  assertEquals(route, '/add-resource');
  assertEquals([...query.keys()], []);
  // Opening /share/ directly (no share) also lands on the form.
  assertEquals(parts(await handle(new Request(`${ORIGIN}/share/`))).route, '/add-resource');
});

Deno.test('the worker leaves every other request alone', async () => {
  const { handle, listeners } = loadWorker();
  assertEquals(await handle(new Request(`${ORIGIN}/`)), null);
  assertEquals(await handle(new Request(`${ORIGIN}/main.dart.js`)), null);
  assertEquals(await handle(new Request(`${ORIGIN}/share/other`, { method: 'POST', body: 'url=https://example.org' })), null);
  assertEquals(await handle(new Request('https://elsewhere.example/share/', { method: 'POST', body: 'x' })), null);
  assert(!('push' in listeners), 'this worker handles shares only');
});

Deno.test('the manifest sends shares to the worker, as a POST', async () => {
  const manifest = JSON.parse(await Deno.readTextFile(new URL('../../web/manifest.json', import.meta.url)));
  assertEquals(manifest.share_target, {
    action: 'share/',
    method: 'POST',
    enctype: 'application/x-www-form-urlencoded',
    params: { title: 'title', text: 'text', url: 'url' },
  });
});
