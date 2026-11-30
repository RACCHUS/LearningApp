// Share target for the outside-study companion (content.companion_capture).
//
// An installed LearningApp appears in the device's Share sheet (Android,
// Windows, ChromeOS). The manifest sends the shared link as a POST to
// /share/. This worker is registered under that scope only, so it never
// controls page loads or caches anything. It answers the POST on the device
// with a redirect to the app's "Add from a link" form, with the link in the
// URL fragment. The shared link therefore reaches no server, and nothing is
// saved until the learner presses Add.
'use strict';

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

const MAX_TITLE = 200;
const MAX_URL = 2000;

function asText(value) {
  return typeof value === 'string' ? value.trim() : '';
}

// Apps often share "Some title https://example.org/x" in one text field.
function firstHttpsUrl(text) {
  const match = /https:\/\/[^\s<>"']+/i.exec(text);
  return match ? match[0].replace(/[),.;!?]+$/, '') : '';
}

// The app route for a shared item. Only an https link is passed on; the app
// cleans and checks it again before showing it.
function addResourceUrl(fields) {
  const title = asText(fields.title);
  const text = asText(fields.text);
  const url = firstHttpsUrl(asText(fields.url)) || firstHttpsUrl(text) || firstHttpsUrl(title);
  const name = (title && title !== url ? title : text.replace(url, ''))
    .replace(/\s+/g, ' ')
    .trim()
    // Punctuation that followed the link ("... https://x.example/a.") is not part of the name.
    .replace(/\s[),.;!?]+$/, '')
    .slice(0, MAX_TITLE);
  const query = new URLSearchParams();
  if (url && url.length <= MAX_URL) query.set('url', url);
  if (name) query.set('title', name);
  const suffix = query.toString();
  return new URL('/#/add-resource' + (suffix ? '?' + suffix : ''), self.location.origin).href;
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  const target = new URL(request.url);
  if (target.origin !== self.location.origin || target.pathname !== '/share/') return;
  event.respondWith((async () => {
    let fields = {};
    if (request.method === 'POST') {
      try {
        const form = await request.formData();
        fields = { title: form.get('title'), text: form.get('text'), url: form.get('url') };
      } catch (_) {
        fields = {};
      }
    }
    return Response.redirect(addResourceUrl(fields), 303);
  })());
});
