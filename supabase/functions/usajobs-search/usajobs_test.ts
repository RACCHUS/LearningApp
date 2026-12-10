import { deepStrictEqual as assertEquals } from 'node:assert/strict';
import { apiRequest, cleanKeyword, parseSearch, postingUrl, searchPageUrl, switchOn } from './usajobs.ts';

const job = (over: Record<string, unknown> = {}) => ({
  MatchedObjectId: '1',
  MatchedObjectDescriptor: {
    PositionTitle: 'Registered  Nurse',
    PositionURI: 'https://www.usajobs.gov/GetJob/ViewDetails/123',
    PositionLocationDisplay: 'Tampa, Florida',
    OrganizationName: 'Veterans Health Administration',
    DepartmentName: 'Department of Veterans Affairs',
    ApplicationCloseDate: '2027-01-15T23:59:59.9970',
    ...over,
  },
});

Deno.test('a career name is cleaned; anything else is refused', () => {
  assertEquals(cleanKeyword('  Registered   nurse '), 'Registered nurse');
  assertEquals(cleanKeyword('Heating, air & refrigeration (HVAC)'), 'Heating, air & refrigeration (HVAC)');
  assertEquals(cleanKeyword('x'), null);
  assertEquals(cleanKeyword('a'.repeat(81)), null);
  assertEquals(cleanKeyword('<script>'), null);
  assertEquals(cleanKeyword(42), null);
});

Deno.test('the request carries the three headers USAJOBS asks for, and only public jobs', () => {
  const req = apiRequest('Registered nurse', 'KEY', 'owner@example.invalid');
  const url = new URL(req.url);
  assertEquals(url.origin + url.pathname, 'https://data.usajobs.gov/api/Search');
  assertEquals(url.searchParams.get('Keyword'), 'Registered nurse');
  assertEquals(url.searchParams.get('ResultsPerPage'), '5');
  assertEquals(url.searchParams.get('WhoMayApply'), 'public');
  assertEquals(req.headers.get('Authorization-Key'), 'KEY');
  assertEquals(req.headers.get('User-Agent'), 'owner@example.invalid');
});

Deno.test('postings keep a few fields and link only to usajobs.gov', () => {
  const answer = parseSearch({
    SearchResult: {
      SearchResultCountAll: 37,
      SearchResultItems: [
        job(),
        job({ PositionURI: 'https://evil.example/job', PositionTitle: 'Phish' }),
        job({ PositionURI: 'http://www.usajobs.gov/GetJob/ViewDetails/9' }),
        job({ OrganizationName: '', ApplicationCloseDate: 'soon' }),
        { MatchedObjectDescriptor: null },
      ],
    },
  }, 'Registered nurse');
  assertEquals(answer.total, 37);
  assertEquals(answer.jobs.length, 2);
  assertEquals(answer.jobs[0], {
    title: 'Registered Nurse',
    organization: 'Veterans Health Administration',
    location: 'Tampa, Florida',
    closes_on: '2027-01-15',
    url: 'https://www.usajobs.gov/GetJob/ViewDetails/123',
  });
  assertEquals(answer.jobs[1].organization, 'Department of Veterans Affairs');
  assertEquals(answer.jobs[1].closes_on, null);
  assertEquals(answer.search_url, 'https://www.usajobs.gov/search/results/?k=Registered%20nurse');
});

Deno.test('a malformed answer gives no jobs, not an error', () => {
  assertEquals(parseSearch(null, 'Nurse').jobs, []);
  assertEquals(parseSearch({ SearchResult: { SearchResultItems: 'x' } }, 'Nurse').total, 0);
  assertEquals(postingUrl('https://usajobs.gov:8443/x'), null);
  assertEquals(searchPageUrl('a&b'), 'https://www.usajobs.gov/search/results/?k=a%26b');
});

Deno.test('the switch must be enabled and release-ready', () => {
  assertEquals(switchOn({ 'content.federal_jobs': { enabled: true, release_ready: true } }, 'content.federal_jobs'), true);
  assertEquals(switchOn({ 'content.federal_jobs': { enabled: true, release_ready: false } }, 'content.federal_jobs'), false);
  assertEquals(switchOn({ 'content.federal_jobs': { enabled: false } }, 'content.federal_jobs'), false);
  assertEquals(switchOn({}, 'content.federal_jobs'), false);
  assertEquals(switchOn(null, 'content.federal_jobs'), false);
});
