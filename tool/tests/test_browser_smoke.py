"""Real-browser guest smoke journeys against a built Flutter web release (plan PR-7, §10 F).

Run against a locally served ``flutter build web --release`` built from
``.env.example`` (placeholder backend, no credentials):

    E2E_BASE_URL=http://127.0.0.1:8765/ python -m pytest tool/tests/test_browser_smoke.py -v

Selectors use the Flutter web accessibility tree (``main.dart`` calls
``SemanticsBinding.instance.ensureSemantics()``), i.e. the same roles and
names a screen reader gets, never canvas coordinates or engine internals.

Every test also enforces two browser-wide guards:

* no uncaught page error, and
* every request goes to an allow-listed host: the app itself, the
  configured Supabase host, and Flutter's own engine/font CDNs. A guest
  session must never contact analytics, AI providers or other third parties.

This guest-only suite stays on the placeholder backend and proves guest
save fails closed. Registered-learner journey 2 is in the separate
``test_browser_signed_in.py`` suite, built with ``E2E_LOCAL_AUTH=true``
and authenticated against disposable local Supabase; the database job's
``lesson_import_local_supabase_test.dart`` also verifies service readback.
"""
from __future__ import annotations

import os
import re
from pathlib import Path
from urllib.parse import urlparse

import pytest
from playwright.sync_api import Page, expect, sync_playwright

BASE_URL = os.environ.get("E2E_BASE_URL", "")
ARTIFACT_DIR = Path(os.environ.get("E2E_ARTIFACT_DIR", "build/e2e-artifacts"))
FLUTTER_CDN_HOSTS = {"www.gstatic.com", "fonts.gstatic.com"}
VIEWPORT = {"width": 1280, "height": 800}  # >= 900dp: NavigationRail layout
APP_READY_TIMEOUT_MS = 45_000

expect.set_options(timeout=15_000)


def _supabase_host(env_text: str) -> str | None:
    for line in env_text.splitlines():
        if line.strip().startswith("SUPABASE_URL="):
            return urlparse(line.split("=", 1)[1].strip()).hostname
    return None


@pytest.fixture(scope="module")
def browser():
    if not BASE_URL:
        pytest.fail("E2E_BASE_URL is not set; serve build/web and point E2E_BASE_URL at it")
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        yield browser
        browser.close()


@pytest.fixture(scope="module")
def allowed_hosts(browser) -> set[str]:
    page = browser.new_page()
    try:
        response = page.request.get(BASE_URL.rstrip("/") + "/assets/.env")
        assert response.ok, f"could not read the served .env asset ({response.status})"
        supabase = _supabase_host(response.text())
    finally:
        page.close()
    assert supabase, "served .env has no SUPABASE_URL"
    return {urlparse(BASE_URL).hostname, supabase} | FLUTTER_CDN_HOSTS


@pytest.fixture
def page(browser, allowed_hosts, request):
    """Fresh guest (empty storage) per test, with page-error and host guards."""
    context = browser.new_context(viewport=VIEWPORT)
    hosts: set[str] = set()
    errors: list[str] = []
    context.on("request", lambda req: hosts.add(urlparse(req.url).hostname or req.url))
    page = context.new_page()
    page.on("pageerror", lambda exc: errors.append(str(exc)))
    failed_before = request.session.testsfailed
    yield page
    if request.session.testsfailed > failed_before:
        # Failure evidence only; synthetic guest data, nothing sensitive.
        ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
        page.screenshot(path=str(ARTIFACT_DIR / f"{request.node.name}.png"), full_page=True)
    context.close()
    unexpected = sorted(h for h in hosts if h not in allowed_hosts and not h.startswith("data:"))
    assert not unexpected, f"guest session contacted non-allow-listed hosts: {unexpected}"
    assert not errors, f"uncaught page errors: {errors}"


def open_app(page: Page, route: str = "/learn", *, reload: bool = False) -> None:
    page.goto(f"{BASE_URL.rstrip('/')}/#{route}")
    if reload:
        page.reload()  # a hash-only goto keeps the running app; force a cold start
    page.get_by_role("button", name="Help", exact=True).wait_for(timeout=APP_READY_TIMEOUT_MS)


def expect_route(page: Page, route: str) -> None:
    page.wait_for_function("r => location.hash === '#' + r", arg=route)


def announced(page: Page, pattern):
    """Text a screen reader announces: plain text or an accessible name."""
    return page.get_by_text(pattern).or_(page.get_by_label(pattern)).first


def choose_grown_up(page: Page):
    """On "who is learning": pick the grown-ups, then the hand-over page
    (docs/ui/learn.md §5.1F) leaves the next tap, the big hand, to the
    learner."""
    page.get_by_role("button", name="Grown-up", exact=True).click()
    expect(page.get_by_text("Now it's your turn", exact=True)).to_be_visible()
    expect_route(page, "/literacy/who")
    page.get_by_role("button", name="Start", exact=True).click()
    expect_route(page, "/literacy")


def rail(page: Page, label: str):
    # NavigationRail destinations: "Library\nTab 2 of 3"
    return page.get_by_role("button", name=re.compile(rf"^{label}\b"))


def test_guest_navigation_and_explicit_pre_reader_routing(page: Page):
    open_app(page)
    expect_route(page, "/learn")
    expect(rail(page, "Learn")).to_have_attribute("aria-current", "true")

    # Ordinary navigation: every primary destination, Help always reachable,
    # and nothing diverts a guest into the literacy track uninvited.
    for label, route in [("Library", "/library"), ("Progress", "/progress"), ("Learn", "/learn")]:
        rail(page, label).click()
        expect_route(page, route)
        expect(rail(page, label)).to_have_attribute("aria-current", "true")
        expect(page.get_by_role("button", name="Help", exact=True)).to_be_visible()

    # Explicit pre-reader entry: the big book picture opens "who is
    # learning", which speaks its question; one tap on a picture chooses,
    # and the learner's own tap on the hand-over page goes in.
    page.get_by_role("button", name=re.compile("Start with pictures", re.IGNORECASE)).click()
    expect_route(page, "/literacy/who")
    expect(page.get_by_role("button", name="Help", exact=True)).to_be_visible()
    # Its own speaker ("Stop" while it talks) replaces the floating
    # controls, which would cover the pictures here.
    expect(page.get_by_role("button", name=re.compile(r"^(Stop|Hear this again)$"))).to_be_visible()
    choose_grown_up(page)
    # The start screen keeps Help and offers three pictures plus More.
    expect(page.get_by_role("button", name="Help", exact=True)).to_be_visible()
    expect(page.get_by_role("button", name="More", exact=True)).to_be_visible()

    # The choice persists in browser storage across a full reload, Learn
    # offers to continue it, and ordinary navigation is not hijacked.
    open_app(page, "/learn", reload=True)
    expect_route(page, "/learn")
    expect(page.get_by_text("Foundational Literacy (Adult)").first).to_be_visible()
    expect(page.get_by_role("button", name=re.compile("Continue with pictures", re.IGNORECASE))).to_be_visible()
    rail(page, "Library").click()
    expect_route(page, "/library")


def test_guest_goal_save_fails_closed(page: Page):
    open_app(page)
    page.get_by_role("button", name=re.compile("Create your own")).click()
    expect(page.get_by_text("Create Learning Goal")).to_be_visible()
    # Flutter web text fields take real key events, not a DOM value fill.
    page.get_by_role("textbox", name=re.compile("Title or Target Role")).click()
    page.keyboard.type("E2E synthetic goal")
    page.get_by_role("button", name="Create Goal").click()
    # No backend session: an honest error, the dialog stays open, no fake success.
    expect(page.get_by_text(re.compile("Could not save a private goal"))).to_be_visible()
    expect(page.get_by_text("Create Learning Goal")).to_be_visible()


def test_guest_figure_it_out_keeps_every_letter_and_filters_library(page: Page):
    """The optional guided start on Learn (docs/ui/learn.md §5.1A).

    Its goal search once lost every other letter on Flutter web (the field
    shared a semantics node with the headings), and the screen once had no
    Help control. Widget tests can't see either; a real browser can.
    """
    open_app(page)
    page.get_by_role("button", name="Help me figure it out", exact=True).click()
    expect(announced(page, re.compile("Where are you starting from"))).to_be_visible()
    expect(page.get_by_role("button", name="Help", exact=True)).to_be_visible()

    page.get_by_role("button", name=re.compile(r"^I know my goal")).click()
    page.wait_for_function("document.activeElement && document.activeElement.tagName === 'INPUT'")
    typed = []
    for letter in "algebra":
        page.keyboard.type(letter)
        page.wait_for_timeout(150)
        typed.append(page.evaluate("document.activeElement.value"))
    assert typed[-1] == "algebra", f"letters lost while typing: {typed}"

    # Back to the first question, then the "not sure" branch opens Library
    # filtered by the answer. Nothing is written for a guest.
    page.get_by_role("button", name="Back").first.click()
    expect(announced(page, re.compile("Where are you starting from"))).to_be_visible()
    page.get_by_role("button", name=re.compile(r"^I don't know what I want yet")).click()
    page.get_by_role("button", name=re.compile(r"^Pass an exam")).click()
    page.wait_for_function("location.hash === '#/library?type=exam'")


GATED_ROUTES = [
    ("/admin/features", "Administrator access required"),
    ("/admin/analytics", "administrative permission required"),
    ("/moderation", 'must have the "moderator" or "admin" role'),
    ("/observability", 'must have the "admin" role'),
    ("/moderation/contributions", "Only moderators and admins can review contributions"),
]


@pytest.mark.parametrize("route,message", GATED_ROUTES, ids=[r for r, _ in GATED_ROUTES])
def test_guest_deep_link_to_protected_console_is_denied(page: Page, route: str, message: str):
    page.goto(f"{BASE_URL.rstrip('/')}/#{route}")
    expect(announced(page, re.compile(re.escape(message)))).to_be_visible(timeout=APP_READY_TIMEOUT_MS)
    expect_route(page, route)
    # Denied consoles expose no management controls.
    for role in ("switch", "checkbox", "slider", "textbox"):
        expect(page.get_by_role(role)).to_have_count(0)


def test_guest_deep_link_to_practice_exam_requires_registration(page: Page):
    page.goto(f"{BASE_URL.rstrip('/')}/#/target/e2e-target/simulation/e2e-version")
    expect(announced(page, re.compile("Sign in to take this exam"))).to_be_visible(
        timeout=APP_READY_TIMEOUT_MS)
    expect(announced(page, re.compile("only once, so it needs an account"))).to_be_visible()
    expect(page.get_by_role("button", name=re.compile(r"^Sign In .{1,3} Register"))).to_be_visible()
    expect(page.get_by_role("button", name=re.compile(r"\b(Start|Begin)\b.*(exam|simulation|attempt)", re.I))).to_have_count(0)


@pytest.mark.parametrize("height", [812, 667])
def test_guest_phone_sees_the_reading_card_without_scrolling(page: Page, height: int):
    """docs/ui/learn.md §5.1A: people who can't read can't read "scroll
    down", so on a phone the book picture must be on screen above the bottom
    navigation, and the pictures that follow must fit without scrolling."""
    page.set_viewport_size({"width": 375, "height": height})
    open_app(page)
    book = page.get_by_role("button", name="Start with pictures", exact=True)
    expect(book).to_be_visible()
    nav_top = page.get_by_role("tab", name=re.compile(r"^Learn\b")).bounding_box()["y"]
    box = book.bounding_box()
    assert box["height"] >= 64, box
    assert box["y"] + box["height"] <= nav_top, (box, nav_top)

    book.click()
    expect_route(page, "/literacy/who")
    choose_grown_up(page)
    more = page.get_by_role("button", name="More", exact=True)
    expect(more).to_be_visible()
    box = more.bounding_box()
    assert box["y"] + box["height"] <= height, (box, height)


# Chromium counts Playwright's own page scripts as a user gesture, so
# navigator.userActivation is always "active" under test. This stands in for
# the browser rule (active only after a real tap, click or key, and not
# carried into a new page) and records what the page asks the browser to say.
_FRESH_VISIT_SOUND_RULES = """
(() => {
  let active = false;
  const mark = (e) => { if (e.isTrusted) active = true; };
  for (const t of ["pointerdown", "mousedown", "keydown", "touchend"]) {
    window.addEventListener(t, mark, true);
  }
  const activation = {
    get hasBeenActive() { return active; },
    get isActive() { return active; },
  };
  Object.defineProperty(Navigator.prototype, "userActivation", {
    get: () => activation, configurable: true,
  });
  window.__spoken = [];
  const synth = window.speechSynthesis;
  if (synth) {
    const speak = synth.speak.bind(synth);
    synth.speak = (utterance) => { window.__spoken.push(utterance.text); return speak(utterance); };
  }
})();
"""


@pytest.mark.parametrize("size", [(375, 667), (1280, 800)], ids=["phone", "desktop"])
def test_pictures_path_tap_to_hear_on_a_fresh_visit(page: Page, size: tuple[int, int]):
    """docs/ui/learn.md §5.1E: browsers block sound until the first tap, so
    a fresh visit on the pictures path shows one big "Tap to hear" speaker.
    It must not push the Continue card or the book picture off a phone's
    screen, and one tap speaks a short line and hides it."""
    width, height = size
    page.set_viewport_size({"width": width, "height": height})
    page.context.add_init_script(_FRESH_VISIT_SOUND_RULES)
    open_app(page)
    # Before the pictures path is chosen, readers never see it.
    expect(page.get_by_role("button", name="Tap to hear", exact=True)).to_have_count(0)
    page.get_by_role("button", name="Start with pictures", exact=True).click()
    choose_grown_up(page)

    open_app(page, "/learn", reload=True)  # a new page: no tap yet
    speaker = page.get_by_role("button", name="Tap to hear", exact=True)
    expect(speaker).to_be_visible()
    assert speaker.bounding_box()["height"] >= 64
    book = page.get_by_role("button", name="Continue with pictures", exact=True)
    primary = page.get_by_role("button", name=re.compile(r"^(Start|Continue|Resume)$"))
    expect(book).to_be_visible()
    expect(primary).to_be_visible()
    if width < 600:
        nav_top = page.get_by_role("tab", name=re.compile(r"^Learn\b")).bounding_box()["y"]
        for target in (primary, book):
            box = target.bounding_box()
            assert box["y"] + box["height"] <= nav_top, (box, nav_top)

    speaker.click()
    expect(speaker).to_have_count(0)
    page.wait_for_function("window.__spoken.some(t => t.startsWith('Sound is on.'))")
    # Leaving Learn and coming back in the same visit doesn't bring it back.
    def nav(label: str):
        if width < 600:
            return page.get_by_role("tab", name=re.compile(rf"^{label}\b"))
        return rail(page, label)

    nav("Library").click()
    expect_route(page, "/library")
    nav("Learn").click()
    expect_route(page, "/learn")
    expect(page.get_by_role("button", name="Continue with pictures", exact=True)).to_be_visible()
    expect(speaker).to_have_count(0)


@pytest.mark.parametrize("size", [(375, 667), (1280, 800)], ids=["phone", "desktop"])
def test_pictures_path_watch_how_demo(page: Page, size: tuple[int, int]):
    """docs/ui/learn.md §5.1A, "Watch how" (research rule 35): a short demo
    offered on "who is learning", never on Learn home. The tap that opens it
    lets it speak the screens' own lines; Skip stops it and goes back. After
    a reload straight onto it, it says nothing until its play button is
    tapped."""
    width, height = size
    page.set_viewport_size({"width": width, "height": height})
    page.context.add_init_script(_FRESH_VISIT_SOUND_RULES)
    open_app(page)
    expect(page.get_by_role("button", name="Watch how", exact=True)).to_have_count(0)
    page.get_by_role("button", name="Start with pictures", exact=True).click()
    expect_route(page, "/literacy/who")
    watch = page.get_by_role("button", name="Watch how", exact=True)
    expect(watch).to_be_visible()
    box = watch.bounding_box()
    assert box["height"] >= 48 and box["y"] + box["height"] <= height, (box, height)

    page.evaluate("window.__spoken = []")
    watch.click()
    skip = page.get_by_role("button", name="Skip", exact=True)
    expect(skip).to_be_visible()
    expect(announced(page, re.compile(r"^Watch how: a grown-up taps the book"))).to_be_visible()
    page.wait_for_function("window.__spoken.some(t => t.startsWith('Learn to read and write'))")
    page.wait_for_function(
        "window.__spoken.some(t => t.startsWith('Who is learning?'))", timeout=15_000
    )
    skip.click()
    expect(page.get_by_role("button", name="Grown-up", exact=True)).to_be_visible()
    expect_route(page, "/literacy/who")
    # Nothing more from the demo once it is skipped.
    spoken = page.evaluate("window.__spoken.length")
    page.wait_for_timeout(2_000)
    assert page.evaluate("window.__spoken.length") == spoken

    # A reload straight onto the demo: no tap yet, so nothing is spoken
    # until the play button is tapped.
    open_app(page, "/literacy/watch", reload=True)
    play = page.get_by_role("button", name="Play", exact=True)
    expect(play).to_be_visible()
    page.wait_for_timeout(1_000)
    assert page.evaluate("window.__spoken") == []
    play.click()
    page.wait_for_function("window.__spoken.some(t => t.startsWith('Learn to read and write'))")


def test_browser_back_right_after_opening_the_pictures_path_keeps_learn(page: Page):
    """Learn opens the pictures path with go(), which replaces the app shell.
    A browser Back while the new screen was still appearing used to mount a
    second shell with the same navigator key, and Learn came back blank
    (only the bottom navigation). Screens opened with go() now appear at
    once; see instantPage() in lib/providers/router_provider.dart."""
    page.set_viewport_size({"width": 375, "height": 667})
    open_app(page)
    page.get_by_role("button", name="Start with pictures", exact=True).click()
    choose_grown_up(page)
    open_app(page, "/learn", reload=True)
    book = page.get_by_role("button", name="Continue with pictures", exact=True)
    for _ in range(3):  # the old bug showed about half the time
        book.click()
        expect_route(page, "/literacy")
        page.go_back()  # no pause: still inside the old transition time
        expect_route(page, "/learn")
        expect(book).to_be_visible()
        expect(page.get_by_role("button", name="Help", exact=True)).to_be_visible()
