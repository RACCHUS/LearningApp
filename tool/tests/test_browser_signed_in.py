"""Registered learner → browser JSON import → reload → persisted lesson readback.

Only runs with the intentionally separate local-Supabase CI build. It does not
mock authentication, use OAuth, or point at any hosted Supabase service.
"""
from __future__ import annotations

import json
import os
import re
from pathlib import Path
from urllib.parse import urlparse
from urllib.request import Request, urlopen
from uuid import uuid4

from playwright.sync_api import expect, sync_playwright

BASE_URL = os.environ.get("E2E_BASE_URL", "")
API_URL = os.environ.get("LOCAL_SUPABASE_URL", "")
SERVICE_KEY = os.environ.get("LOCAL_SUPABASE_SERVICE_ROLE_KEY", "")
ARTIFACT_DIR = Path(os.environ.get("E2E_ARTIFACT_DIR", "build/e2e-artifacts"))
LOOPBACK = {"127.0.0.1", "localhost", "::1"}
ALLOWED_EXTERNAL = {"www.gstatic.com", "fonts.gstatic.com"}

expect.set_options(timeout=15_000)


def _require_local_configuration() -> None:
    for name, url in (("E2E_BASE_URL", BASE_URL), ("LOCAL_SUPABASE_URL", API_URL)):
        parsed = urlparse(url)
        if parsed.scheme != "http" or parsed.hostname not in LOOPBACK:
            raise AssertionError(f"{name} must be an explicit loopback HTTP address")
    if not SERVICE_KEY:
        raise AssertionError("LOCAL_SUPABASE_SERVICE_ROLE_KEY missing (local admin cleanup required)")


def _admin(path: str, method: str, payload: dict | None = None):
    # Only call after _require_local_configuration. Never print the service key.
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    request = Request(
        API_URL.rstrip("/") + path,
        data=data,
        method=method,
        headers={
            "apikey": SERVICE_KEY,
            "Authorization": f"Bearer {SERVICE_KEY}",
            "Content-Type": "application/json",
            "Prefer": "return=representation",
        },
    )
    with urlopen(request, timeout=15) as response:
        body = response.read()
        return json.loads(body) if body else None


def _enter_flutter_text(page, label: str, value: str) -> None:
    """Flutter Web can drop the first key immediately after first focus.

    Check the actual semantic input value before submitting. If an initial
    focus handoff ate a key, re-enter it while the field is already focused.
    Do not weaken the assertion or silently accept truncated credentials.
    """
    field = page.get_by_role("textbox", name=label)
    field.click()
    page.keyboard.type(value)
    if field.input_value() != value:
        field.click()
        page.keyboard.press("ControlOrMeta+A")
        page.keyboard.type(value)
    assert field.input_value() == value, f"{label} did not receive its complete input"


def test_registered_learner_import_reload_and_readback():
    _require_local_configuration()
    email = f"browser-it-{uuid4()}@example.test"
    password = f"BrowserIT-{uuid4()}!"
    title = f"Browser persistence {uuid4().hex[:12]}"
    learner_id = None
    page = None
    errors = []
    observed_hosts = set()
    failed = False

    try:
        user = _admin("/auth/v1/admin/users", "POST", {
            "email": email, "password": password, "email_confirm": True,
        })
        learner_id = user["id"]
        # Provision the app's FK-backed profile before the UI write. The
        # normal AuthProvider profile sync still runs after sign-in.
        _admin("/rest/v1/users", "POST", {
            "id": learner_id, "email": email,
        })

        with sync_playwright() as pw:
            browser = pw.chromium.launch()
            context = browser.new_context(viewport={"width": 1280, "height": 800})
            context.on("request", lambda req: observed_hosts.add(urlparse(req.url).hostname or req.url))
            page = context.new_page()
            page.on("pageerror", lambda error: errors.append(str(error)))
            try:
                page.goto(BASE_URL.rstrip("/") + "/#/login")
                expect(page.get_by_role("textbox", name="Local test email")).to_be_visible(timeout=45_000)
                _enter_flutter_text(page, "Local test email", email)
                _enter_flutter_text(page, "Local test password", password)
                page.get_by_role("button", name="Sign in to local test account").click()
                expect(page.get_by_role("button", name="Help", exact=True)).to_be_visible(timeout=45_000)
                page.wait_for_function("location.hash === '#/learn'")

                # Actual widget interaction, production LessonImportService and PostgREST.
                page.goto(BASE_URL.rstrip("/") + "/#/create-lesson?tab=json")
                expect(page.get_by_text("Create New Lesson")).to_be_visible(timeout=45_000)
                payload = {
                    "lesson": {
                        "title": title,
                        "description": "Synthetic registered-browser integration lesson",
                        "tags": ["browser-it"],
                    },
                    "content": [
                        {"type": "term", "term": "Browser Alpha",
                         "definition": "The first persisted browser term"},
                        {"type": "mcq", "question": "Browser question: two plus two?",
                         "options": ["3", "4", "5", "6"], "correct_answer": 1,
                         "explanation": "Two plus two is four."},
                    ],
                }
                # Flutter's first-focus handoff may swallow an editor key
                # (as the local sign-in test demonstrated). Check the full
                # JSON that reached the actual user-facing field rather than
                # mistaking a truncated payload for an importer regression.
                editor = page.get_by_role("textbox").first
                json_text = json.dumps(payload)
                editor.click()
                page.keyboard.type(json_text)
                if editor.input_value() != json_text:
                    editor.click()
                    page.keyboard.press("ControlOrMeta+A")
                    page.keyboard.insert_text(json_text)
                assert editor.input_value() == json_text, (
                    "JSON editor did not receive the complete input "
                    f"(got {len(editor.input_value())} of {len(json_text)} characters)"
                )
                import_button = page.get_by_role("button", name="Import Lesson")
                try:
                    expect(import_button).to_be_enabled(timeout=20_000)
                except AssertionError:
                    # If the editor is correct but preflight still rejects
                    # the fixture, preserve its diagnostic instead of a
                    # generic 'button disabled' CI failure.
                    raise AssertionError(
                        "Valid, complete JSON did not enable Import Lesson. "
                        f"Visible UI: {page.locator('body').aria_snapshot()[:3500]}"
                    ) from None
                # A lesson-row insert precedes content writes. Wait for the
                # *questions* insert too: otherwise navigating away after the
                # lesson POST could interrupt the rest of the import.
                with page.expect_response(
                    lambda response: response.request.method == "POST"
                    and "/rest/v1/questions" in response.url
                    and 200 <= response.status < 300,
                    timeout=25_000,
                ) as saved_questions:
                    with page.expect_response(
                        lambda response: response.request.method == "POST"
                        and "/rest/v1/lessons" in response.url
                        and 200 <= response.status < 300,
                        timeout=25_000,
                    ) as created_response:
                        import_button.click()
                assert saved_questions.value.ok, "question persistence did not complete"
                created = created_response.value.json()
                lesson_row = created[0] if isinstance(created, list) else created
                lesson_id = lesson_row["id"]
                assert lesson_row["user_id"] == learner_id, "lesson belongs to a different learner"
                assert lesson_row["visibility"] == "private", "new lesson must be private"

                # Full document reload, not SPA-only route change, followed by
                # a fresh production lesson-provider fetch with the same session.
                page.goto(BASE_URL.rstrip("/") + f"/#/lesson/{lesson_id}")
                page.reload()
                # A lesson opens straight in the reader, with no mode picker.
                expect(page.get_by_text(title).first).to_be_visible(timeout=45_000)
                expect(page.get_by_text("Private").first).to_be_visible()
                # Flutter Web semantics combines block contents into named
                # groups; individual Text widgets are not separate text nodes.
                # Assert the actual restored callout and practice-prompt
                # accessibility groups exposed by RichLessonReader.
                expect(page.get_by_role(
                    "group", name=re.compile(r"KEY CONCEPT.*Browser Alpha")
                )).to_be_visible(timeout=30_000)
                expect(page.get_by_role(
                    "group", name=re.compile(r"PRACTICE RETRIEVAL.*Browser question: two plus two")
                )).to_be_visible(timeout=30_000)

                # Independent persisted DB check, not a cached browser object.
                lesson_rows = _admin(f"/rest/v1/lessons?id=eq.{lesson_id}&select=id,user_id,visibility", "GET")
                term_rows = _admin(f"/rest/v1/terms?lesson_id=eq.{lesson_id}&select=term,definition", "GET")
                question_rows = _admin(
                    f"/rest/v1/questions?lesson_id=eq.{lesson_id}&select=question_text,correct_answer,explanation",
                    "GET",
                )
                assert len(lesson_rows) == 1 and lesson_rows[0]["user_id"] == learner_id
                assert term_rows == [{"term": "Browser Alpha", "definition": "The first persisted browser term"}]
                assert len(question_rows) == 1
                assert question_rows[0]["correct_answer"] == 1
                assert question_rows[0]["explanation"] == "Two plus two is four."
                unexpected = observed_hosts - LOOPBACK - ALLOWED_EXTERNAL
                assert not unexpected, f"unexpected browser request hosts: {sorted(unexpected)}"
                assert not errors, f"uncaught page errors: {errors}"
            except BaseException:
                failed = True
                ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
                if page is not None:
                    page.screenshot(path=str(ARTIFACT_DIR / "signed-in-readback.png"), full_page=True)
                raise
            finally:
                context.close()
                browser.close()
    finally:
        if learner_id:
            # Cleanup must run after success or failure. All requests are local,
            # with synthetic records only. Foreign-key children cascade on lesson removal.
            cleanup_errors = []
            for path, method in [
                (f"/rest/v1/lessons?user_id=eq.{learner_id}", "DELETE"),
                (f"/rest/v1/users?id=eq.{learner_id}", "DELETE"),
                (f"/auth/v1/admin/users/{learner_id}", "DELETE"),
            ]:
                try:
                    _admin(path, method)
                except Exception as exc:
                    cleanup_errors.append(type(exc).__name__)
            if cleanup_errors and not failed:
                raise AssertionError(f"local synthetic-user cleanup failed: {cleanup_errors}")


def _sign_in(page, email: str, password: str) -> None:
    page.goto(BASE_URL.rstrip("/") + "/#/login")
    expect(page.get_by_role("textbox", name="Local test email")).to_be_visible(timeout=45_000)
    _enter_flutter_text(page, "Local test email", email)
    _enter_flutter_text(page, "Local test password", password)
    page.get_by_role("button", name="Sign in to local test account").click()


def test_guest_goal_is_kept_after_logging_in():
    """Guest starts a goal → logs in → says "Keep it" → the goal is still on
    Learn, a learning_contexts row lands for the account, and a fresh browser
    signed in to the same account sees it (docs/ui/learn.md §5.1D)."""
    _require_local_configuration()
    email = f"browser-guest-{uuid4()}@example.test"
    password = f"BrowserIT-{uuid4()}!"
    learner_id = None
    page = None
    errors = []
    failed = False

    targets = _admin(
        "/rest/v1/learning_targets?is_public=eq.true&select=id,title&order=title&limit=1",
        "GET",
    )
    assert targets, "the local stack has no public goal to start"
    target_id, target_title = targets[0]["id"], targets[0]["title"]

    try:
        user = _admin("/auth/v1/admin/users", "POST", {
            "email": email, "password": password, "email_confirm": True,
        })
        learner_id = user["id"]
        _admin("/rest/v1/users", "POST", {"id": learner_id, "email": email})

        with sync_playwright() as pw:
            browser = pw.chromium.launch()
            context = browser.new_context(viewport={"width": 1280, "height": 800})
            page = context.new_page()
            page.on("pageerror", lambda error: errors.append(str(error)))
            try:
                # 1. As a guest (no session), start the goal.
                page.goto(BASE_URL.rstrip("/") + f"/#/target/{target_id}")
                start = page.get_by_role(
                    "button", name=re.compile(r"Start Learning|Track this goal")
                )
                expect(start).to_be_visible(timeout=45_000)
                start.click()
                page.wait_for_function("location.hash === '#/learn'")
                expect(page.get_by_text(target_title).first).to_be_visible(timeout=30_000)

                # 2. Log in: the app asks before keeping anything.
                _sign_in(page, email, password)
                expect(page.get_by_text("Keep what you did as a guest?")).to_be_visible(
                    timeout=45_000
                )
                expect(page.get_by_text(re.compile(re.escape(target_title))).first).to_be_visible()
                with page.expect_response(
                    lambda response: response.request.method == "POST"
                    and "/rest/v1/learning_contexts" in response.url
                    and 200 <= response.status < 300,
                    timeout=30_000,
                ):
                    page.get_by_role("button", name="Keep it", exact=True).click()

                # 3. The goal is still on Learn, now the account's.
                page.wait_for_function("location.hash === '#/learn'")
                expect(page.get_by_text(target_title).first).to_be_visible(timeout=30_000)
                rows = _admin(
                    f"/rest/v1/learning_contexts?user_id=eq.{learner_id}"
                    f"&root_id=eq.{target_id}&select=id,label,root_type",
                    "GET",
                )
                assert len(rows) == 1, f"expected one learning_contexts row, got {rows}"
                assert rows[0]["label"] == target_title
                assert rows[0]["root_type"] == "target"

                # 4. A fresh browser for the same account has it too, and has
                # no guest work to ask about.
                other = browser.new_context(viewport={"width": 1280, "height": 800})
                other_page = other.new_page()
                other_page.on("pageerror", lambda error: errors.append(str(error)))
                _sign_in(other_page, email, password)
                other_page.wait_for_function("location.hash === '#/learn'")
                expect(other_page.get_by_text(target_title).first).to_be_visible(timeout=45_000)
                expect(other_page.get_by_text("Keep what you did as a guest?")).to_have_count(0)
                other.close()
                assert not errors, f"uncaught page errors: {errors}"
            except BaseException:
                failed = True
                ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
                if page is not None:
                    page.screenshot(path=str(ARTIFACT_DIR / "guest-adoption.png"), full_page=True)
                raise
            finally:
                context.close()
                browser.close()
    finally:
        if learner_id:
            cleanup_errors = []
            for path, method in [
                (f"/rest/v1/learning_contexts?user_id=eq.{learner_id}", "DELETE"),
                (f"/rest/v1/users?id=eq.{learner_id}", "DELETE"),
                (f"/auth/v1/admin/users/{learner_id}", "DELETE"),
            ]:
                try:
                    _admin(path, method)
                except Exception as exc:
                    cleanup_errors.append(type(exc).__name__)
            if cleanup_errors and not failed:
                raise AssertionError(f"local synthetic-user cleanup failed: {cleanup_errors}")
