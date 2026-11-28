#!/usr/bin/env python3
"""Remaining student API checks; credentials are read from stdin and never logged."""

import argparse
import datetime as dt
import json
import re
import sys
import urllib.parse
import uuid
from pathlib import Path

from real_student_probe import add_case, default_base_url, envelope_ok, request

PROFILE_FIELDS = ("full_name", "avatar_url", "cover_url", "bio", "timezone", "gender", "date_of_birth")
MAX_RELATION_PAGES = 100
ALLOWED_ALIASES = frozenset(("son", "nam", "nhu", "dung"))


def valid_accounts(accounts):
    if not isinstance(accounts, list) or len(accounts) != 2 or any(not isinstance(a, dict) for a in accounts):
        return False
    aliases = [account.get("alias") for account in accounts]
    return (all(isinstance(alias, str) and alias in ALLOWED_ALIASES for alias in aliases)
            and len(set(aliases)) == 2
            and all(isinstance(a.get("email"), str) and isinstance(a.get("password"), str) for a in accounts))


def rows(body, *keys):
    data = body.get("data") if isinstance(body, dict) else None
    for key in keys:
        if isinstance(data, dict) and isinstance(data.get(key), list):
            return data[key]
    if isinstance(data, list):
        return data
    return []


def contains_user(body, user_id):
    data = body.get("data") if isinstance(body, dict) else None
    items = data.get("items") if isinstance(data, dict) else None
    return contains_user_rows(items, user_id)


def contains_user_rows(items, user_id):
    known, found = relation_items_state(items, user_id)
    return known and found


def relation_items_state(items, user_id):
    if not isinstance(items, list):
        return False, False
    found = False
    nested_keys = ("user", "requester", "receiver", "follower", "followed_user",
                   "following_user", "blocked_user", "friend")
    id_keys = ("user_id", "id", "requester_id", "receiver_id", "addressee_id",
               "follower_id", "followed_id", "blocked_user_id", "friend_id")
    for row in items:
        if not isinstance(row, dict):
            return False, False
        users = [row[k] for k in nested_keys if isinstance(row.get(k), dict)]
        if any(k in row and row[k] is not None and not isinstance(row[k], dict) for k in nested_keys):
            return False, False
        ids = []
        for user in users:
            nested_ids = []
            for key in id_keys:
                if key in user:
                    if type(user[key]) is not int:
                        return False, False
                    nested_ids.append(user[key])
            if not nested_ids:
                return False, False
            ids.extend(nested_ids)
        if "user_id" in row:
            if type(row["user_id"]) is not int:
                return False, False
            ids.append(row["user_id"])
        explicit_ids = tuple(k for k in id_keys if k not in ("id", "user_id"))
        for key in explicit_ids:
            if key in row:
                if type(row[key]) is not int:
                    return False, False
                ids.append(row[key])
        if not users and not any(key in row for key in explicit_ids):
            if "user_id" in row:
                if type(row["user_id"]) is not int:
                    return False, False
                ids.append(row["user_id"])
            elif "id" in row:
                if type(row["id"]) is not int:
                    return False, False
                ids.append(row["id"])
        if not ids:
            return False, False
        found = found or user_id in ids
    return True, found


def relation_page(body):
    data = body.get("data") if isinstance(body, dict) else None
    pagination = data.get("pagination") if isinstance(data, dict) else None
    items = data.get("items") if isinstance(data, dict) else None
    if not isinstance(items, list) or not isinstance(pagination, dict) or type(pagination.get("has_next")) is not bool:
        return False, [], None, None
    after = pagination.get("after")
    if pagination["has_next"] and (after is None or str(after) == ""):
        return False, [], None, None
    return True, items, pagination["has_next"], after


def relation_outcome(complete, found, baseline=False, expected_present=False):
    if not complete:
        return "WAITING"
    if found == expected_present:
        return "PASS"
    return "WAITING" if baseline else "FAIL"


def result_data(body):
    data = body.get("data") if isinstance(body, dict) else None
    return data if isinstance(data, dict) else {}


def safe_path(path):
    return re.sub(r"(?<=/)\d+(?=/|$)", "{id}", path)


def bio_fits(value, marker):
    return len((value + " " + marker).encode("utf-16-le")) // 2 <= 500


def profile_matches(profile, expected, present):
    return isinstance(profile, dict) and all(
        (key in profile) == present[key] and profile.get(key) == value
        for key, value in expected.items()
    )


def nonrestorable_question_write(method, path):
    return method.upper() == "POST" and re.fullmatch(
        r"/questions/\d+/(?:answer|rate)", urllib.parse.urlsplit(path).path
    ) is not None


def resolve_base_url(override, configured):
    expected = configured.rstrip("/")
    base = (override or expected).rstrip("/")
    parsed = urllib.parse.urlparse(base)
    if (base != expected or parsed.scheme != "https" or not parsed.netloc
            or parsed.username or parsed.password or parsed.query or parsed.fragment):
        raise ValueError("API base must match the configured HTTPS origin")
    return base


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output")
    parser.add_argument("--self-check", action="store_true")
    args = parser.parse_args()
    if args.self_check:
        assert contains_user({"data": {"items": [{"user": {"user_id": 7}}]}}, 7)
        assert not contains_user({"data": {"items": [{"user": {"user_id": 8}}]}}, 7)
        assert contains_user_rows([{"requester": {"user_id": 3}, "receiver": {"user_id": 7}}], 7)
        assert relation_items_state([{"unexpected": "shape"}], 7) == (False, False)
        assert relation_items_state([{"requester": {"user_id": 3}, "receiver": {}}], 7) == (False, False)
        assert valid_accounts([{"alias": "nhu", "email": "a", "password": "b"},
                              {"alias": "dung", "email": "c", "password": "d"}])
        assert not valid_accounts([{"alias": "son", "email": "a", "password": "b"},
                                   {"alias": "son", "email": "c", "password": "d"}])
        assert not valid_accounts([{"alias": "unknown", "email": "a", "password": "b"},
                                   {"alias": "nam", "email": "c", "password": "d"}])
        assert rows({"data": {"items": [1]}}, "contents", "items") == [1]
        assert relation_page({"data": {"items": [], "pagination": {"has_next": False}}}) == (True, [], False, None)
        for incomplete in ({"data": {"items": []}},
                           {"data": {"items": [], "pagination": {"has_next": True}}},
                           {"data": {"rows": [], "pagination": {"has_next": False}}}):
            assert relation_page(incomplete)[0] is False
            assert relation_outcome(relation_page(incomplete)[0], False, baseline=True) == "WAITING"
        assert relation_page({"data": {"items": [], "pagination": {"has_next": True, "after": "next"}}})[2] is True
        assert relation_outcome(False, False, baseline=True) == "WAITING"
        assert relation_outcome(True, True, baseline=True) == "WAITING"
        assert profile_matches({"bio": None, "full_name": "QA"},
                               {"bio": None, "full_name": "QA"},
                               {"bio": True, "full_name": True})
        assert not profile_matches({"full_name": "QA"},
                                   {"bio": None, "full_name": "QA"},
                                   {"bio": True, "full_name": True})
        assert bio_fits("😀" * 238, "x" * 20) and not bio_fits("😀" * 240, "x" * 20)
        assert nonrestorable_question_write("POST", "/questions/7/answer")
        assert nonrestorable_question_write("POST", "/questions/7/rate")
        assert not nonrestorable_question_write("GET", "/questions/7/ratings")
        assert resolve_base_url(None, "https://snsqb.duckdns.org/api/v1") == "https://snsqb.duckdns.org/api/v1"
        try:
            resolve_base_url("https://example.invalid/api/v1", "https://snsqb.duckdns.org/api/v1")
            raise AssertionError("foreign API origin was accepted")
        except ValueError:
            pass
        assert safe_path("/questions/123/answer") == "/questions/{id}/answer"
        safe_case = []
        add_case(safe_case, "SAFE", "GET", "/users/me", "shape only", 200,
                 {"code": "1000", "data": {"email": "private@example.test", "token": "secret"}})
        assert "private@example.test" not in json.dumps(safe_case) and "secret" not in json.dumps(safe_case)
        print("self-check PASS")
        return 0
    if not args.output:
        parser.error("--output is required for an API run")

    try:
        supplied = json.load(sys.stdin)
        accounts = supplied["accounts"]
        base = resolve_base_url(supplied.get("base_url"), default_base_url())
        if not valid_accounts(accounts):
            raise ValueError
    except Exception:
        print("input BLOCKED", file=sys.stderr)
        return 2

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    cases, sessions, failures = [], [], []
    profile_original = None
    profile_payload = None
    profile_attempted = False
    friend_request_attempted = False
    pending_request_created = False
    friendship_created = False
    friendship_cleanup_done = False
    auto_follow_cleanup_done = False
    auto_follow_needs_cleanup = False
    block_was_attempted = False
    block_created = False
    block_cleanup_done = False
    social_cleanup_confirmed = True
    block_cleanup_confirmed = True
    profile_cleanup_confirmed = True
    marker = "QA_20261128_" + uuid.uuid4().hex[:12]

    def record(case_id, method, path, expected, status, body, error=None, force=None):
        outcome = add_case(cases, case_id, method, safe_path(path), expected, status, body, error, force)
        if outcome == "FAIL":
            failures.append(case_id)
        return outcome

    def call(session, method, path, case_id, expected, payload=None, force=None):
        if nonrestorable_question_write(method, path):
            raise RuntimeError("nonrestorable question writes are disabled")
        status, body, error = request(base, method, path,
                                      session.get("access") if session else None, payload)
        if method == "GET" and status in (404, 405):
            force = "WAITING"
        record(case_id, method, path, expected, status, body, error, force)
        return status, body, error

    def full_list_contains(owner, other, path, case_id, baseline=False, expected_present=False, observe=False):
        cursor, seen, found, last = None, set(), False, (None, None, None)
        # shortcut: stop after 100 pages (5,000 relationships); raise if a QA account can exceed this.
        for page in range(MAX_RELATION_PAGES):
            page_path = path + ("&" if "?" in path else "?") + "limit=50"
            if cursor is not None:
                page_path += "&" + urllib.parse.urlencode({"after": cursor})
            status, body, error = call(owner, "GET", page_path, case_id + "-PAGE-" + str(page + 1),
                                       "recognized relation page")
            last = (status, body, error)
            if not envelope_ok(status, body):
                break
            recognized, items, has_next, after = relation_page(body)
            if not recognized:
                break
            recognized_items, includes_target = relation_items_state(items, other["user_id"])
            if not recognized_items:
                break
            found = found or includes_target
            if not has_next:
                outcome = "PASS" if observe else relation_outcome(True, found, baseline, expected_present)
                record(case_id + "-ASSERT", "GET", path,
                       "all pages loaded; target state observed" if observe else
                       "all pages loaded; target " + ("present" if expected_present else "absent"),
                       status, body, error, outcome)
                return found if observe else outcome
            cursor = str(after)
            if cursor in seen:
                break
            seen.add(cursor)
        status, body, error = last
        record(case_id + "-ASSERT", "GET", path,
               "all pages have recognized items/pagination and end with has_next=false",
               status, body, error, "WAITING" if observe else relation_outcome(False, found, baseline, expected_present))
        return None if observe else relation_outcome(False, found, baseline, expected_present)

    def pair_is_clear(prefix, baseline=False):
        outcomes = []
        list_specs = ((sessions[0], sessions[1], "/friendships"),
                      (sessions[1], sessions[0], "/friendships"),
                      (sessions[0], sessions[1], "/friendships/requests/sent"),
                      (sessions[0], sessions[1], "/friendships/requests/received"),
                      (sessions[1], sessions[0], "/friendships/requests/sent"),
                      (sessions[1], sessions[0], "/friendships/requests/received"),
                      (sessions[0], sessions[1], "/blocks"), (sessions[1], sessions[0], "/blocks"),
                      (sessions[0], sessions[1], "/follows/following"), (sessions[0], sessions[1], "/follows/followers"),
                      (sessions[1], sessions[0], "/follows/following"), (sessions[1], sessions[0], "/follows/followers"))
        for i, (owner, other, path) in enumerate(list_specs):
            state = full_list_contains(owner, other, path, f"{prefix}-{i+1}", baseline)
            outcomes.append(state)
        return False if "FAIL" in outcomes else None if "WAITING" in outcomes else True

    try:
        for account in accounts:
            device = "qa-remaining-" + uuid.uuid4().hex
            status, body, error = request(base, "POST", "/auth/login", payload={
                "email": account["email"], "password": account["password"], "device_id": device,
                "platform": "ANDROID", "device_name": "QuizHub QA remaining probe",
                "os_version": "QA", "app_version": "QA",
            })
            record("REM-AUTH-" + account["alias"], "POST", "/auth/login",
                   "test student login", status, body, error)
            data = result_data(body)
            token = data.get("access_token")
            if not envelope_ok(status, body) or not isinstance(token, str):
                raise RuntimeError("login unavailable")
            session = {"alias": account["alias"], "access": token, "device": device}
            sessions.append(session)
            status, body, error = call(session, "GET", "/users/me", "REM-IDENTITY-" + account["alias"],
                                       "student role and numeric user ID")
            profile = result_data(body)
            session["user_id"] = profile.get("user_id")
            session["role"] = profile.get("role")
            if not envelope_ok(status, body) or session["role"] != "STUDENT" or type(session["user_id"]) is not int:
                raise RuntimeError("student identity not confirmed")

        account_a, account_b = sessions
        if account_a["user_id"] == account_b["user_id"]:
            raise RuntimeError("test accounts resolve to the same user")

        # Update one reversible field only when its original value can be restored exactly.
        status, body, error = call(account_a, "GET", "/users/me", "REM-PROFILE-BASELINE",
                                   "profile bio is a string and can be restored")
        profile = result_data(body)
        original_bio = profile.get("bio")
        profile_original = {k: profile.get(k) for k in PROFILE_FIELDS}
        profile_original_present = {k: k in profile for k in PROFILE_FIELDS}
        profile_payload = {k: v for k, v in profile_original.items() if v is not None}
        if (envelope_ok(status, body) and isinstance(original_bio, str) and bio_fits(original_bio, marker)
                and isinstance(profile.get("full_name"), str)):
            profile_attempted = True
            changed = original_bio + " " + marker
            temporary = dict(profile_original, bio=changed)
            temporary_present = dict(profile_original_present, bio=True)
            temporary_payload = dict(profile_payload, bio=changed)
            status, body, error = call(account_a, "PUT", "/users/me", "REM-PROFILE-UPDATE",
                                       "change bio while preserving all baseline writable fields", temporary_payload)
            if envelope_ok(status, body):
                status, body, error = call(account_a, "GET", "/users/me", "REM-PROFILE-VERIFY",
                                           "read back temporary bio")
                record("REM-PROFILE-ASSERT", "GET", "/users/me", "all writable fields match temporary baseline",
                       status, body, error,
                       "PASS" if envelope_ok(status, body) and profile_matches(
                           result_data(body), temporary, temporary_present) else "FAIL")
        else:
            record("REM-PROFILE-SKIP", "PUT", "/users/me", "successful profile baseline, restorable bio, and max length required",
                   status, body, error, "WAITING")

        # The catalog contract exposes only approved public practice sets.
        fixture_path = "/search?type=SESSION"
        resolved = None
        for query, suffix in (("it4409", "IT4409"), (None, "DEFAULT")):
            params = {"type": "SESSION", "limit": "50"}
            if query:
                params["query"] = query
            search_path = "/search?" + urllib.parse.urlencode(params)
            status, body, error = call(account_a, "GET", search_path,
                                      "REM-RESOLVED-SEARCH-" + suffix,
                                      "search for public RESOLVED sessions")
            search_data = result_data(body)
            search_items = search_data.get("items") if isinstance(search_data.get("items"), list) else []
            resolved = next((item.get("session") for item in search_items if isinstance(item, dict)
                             and isinstance(item.get("session"), dict)
                             and item["session"].get("status") == "RESOLVED"
                             and type(item["session"].get("session_id")) is int), None)
            if resolved:
                fixture_path = "/search?type=SESSION&query=" + query if query else "/search?type=SESSION"
                break
        if not resolved:
            fixture_path = "/sessions/practice-catalog"
            status, body, error = call(account_a, "GET", "/sessions/practice-catalog?limit=20",
                                       "REM-CATALOG", "public resolved practice catalog fallback")
            catalog = rows(body, "contents", "items")
            resolved = next((item for item in catalog if isinstance(item, dict)
                             and type(item.get("session_id")) is int), None)
        if envelope_ok(status, body) and resolved:
            session_id = resolved["session_id"]
            record("REM-PUBLIC-RESOLVED-FIXTURE", "GET", fixture_path,
                   "public resolved practice-set fixture with numeric session ID",
                   status, body, force="PASS")
            status, body, error = call(account_a, "GET", "/sessions/my-submissions?status=RESOLVED&limit=50",
                                       "REM-OWN-RESOLVED-LIST", "check whether a resolved search fixture is owned by this student")
            owned = any(isinstance(item, dict) and item.get("session_id", item.get("id")) == session_id
                        and item.get("status") == "RESOLVED" for item in rows(body, "contents", "items"))
            if owned:
                detail_path = f"/sessions/my-submissions/{session_id}"
                status, body, error = request(base, "GET", detail_path, account_a["access"])
                detail = result_data(body)
                record("REM-OWN-RESOLVED-DETAIL", "GET", detail_path,
                       "detail returns this own RESOLVED fixture", status, body, error,
                       "PASS" if envelope_ok(status, body) and detail.get("status") == "RESOLVED"
                       and detail.get("session_id", detail.get("id")) == session_id
                       else "WAITING" if status in (404, 405) else "FAIL")
            else:
                record("REM-OWN-RESOLVED-DETAIL", "GET", "/sessions/my-submissions/{sessionId}",
                       "own resolved detail requires a matching owned session", None, None, force="WAITING")
            status, practice_body, error = call(account_a, "GET", f"/sessions/{session_id}/questions",
                                                "REM-PRACTICE", "read public resolved practice set")
            practice = result_data(practice_body)
            questions = practice.get("questions") if isinstance(practice.get("questions"), list) else []
            record("REM-PUBLIC-DETAIL", "GET", f"/sessions/{session_id}/questions",
                   "practice detail includes session ID and question list", status, practice_body, error,
                   "PASS" if envelope_ok(status, practice_body) and practice.get("session_id") == session_id
                   else "WAITING" if status in (404, 405) else "FAIL")
            question = next((q for q in questions if isinstance(q, dict)
                             and type(q.get("question_id", q.get("id"))) is int), None)
            if question:
                qid = question.get("question_id", question.get("id"))
                call(account_a, "GET", f"/questions/{qid}/statistics", "REM-QUESTION-STATS",
                     "read public question statistics")
                call(account_a, "GET", f"/questions/{qid}/ratings?limit=10", "REM-RATINGS",
                     "read public question ratings")
                record("REM-ANSWER", "POST", f"/questions/{qid}/answer",
                       "WAITING: answer is a permanent one-time interaction without cleanup", None, None, force="WAITING")
                record("REM-RATE", "POST", f"/questions/{qid}/rate",
                       "WAITING: rating is a persistent public interaction without cleanup", None, None, force="WAITING")
            else:
                record("REM-QUESTION-SKIP", "GET", "/questions/{questionId}/statistics",
                       "catalog session has no question with numeric ID", None, None, force="WAITING")
                record("REM-ANSWER", "POST", "/questions/{questionId}/answer",
                       "WAITING: no question fixture and answer has no cleanup", None, None, force="WAITING")
                record("REM-RATE", "POST", "/questions/{questionId}/rate",
                       "WAITING: no question fixture and rating has no cleanup", None, None, force="WAITING")
        else:
            record("REM-PUBLIC-RESOLVED-FIXTURE", "GET", fixture_path,
                   "wait when catalog is unavailable or has no usable public fixture",
                   status, body, error, "WAITING" if envelope_ok(status, body) or status in (404, 405) else None)
            for case, path in (("REM-PUBLIC-DETAIL", "/sessions/{sessionId}/questions"),
                               ("REM-PRACTICE", "/sessions/{sessionId}/questions"),
                               ("REM-QUESTION-STATS", "/questions/{questionId}/statistics"),
                               ("REM-RATINGS", "/questions/{questionId}/ratings")):
                record(case, "GET", path, "requires a public RESOLVED fixture", None, None, force="WAITING")
            record("REM-ANSWER", "POST", "/questions/{questionId}/answer",
                   "WAITING: permanent one-time interaction has no cleanup", None, None, force="WAITING")
            record("REM-RATE", "POST", "/questions/{questionId}/rate",
                   "WAITING: persistent public interaction has no cleanup", None, None, force="WAITING")

        # Only mutate the A/B pair if all relevant relationship lists prove a clean baseline.
        clear = pair_is_clear("REM-REL-BASELINE", baseline=True)
        if clear:
            safe_to_continue = False
            friend_request_attempted = True
            status, body, error = call(account_a, "POST", "/friendships/request", "REM-FRIEND-REQUEST",
                                       "send request from A to B", {"addressee_id": account_b["user_id"]})
            if envelope_ok(status, body):
                pending_request_created = True
                status, body, error = call(account_b, "POST", "/friendships/accept", "REM-FRIEND-ACCEPT",
                                           "B accepts A request", {"requester_id": account_a["user_id"]})
                friendship_created = envelope_ok(status, body)
                if friendship_created:
                    pending_request_created = False
                full_list_contains(account_a, account_b, "/friendships", "REM-FRIEND-VERIFY", expected_present=True)
                if friendship_created:
                    status, body, error = call(account_a, "DELETE", f"/friendships/{account_b['user_id']}",
                                               "REM-FRIEND-CLEANUP", "remove only friendship created by this run")
                    friendship_cleanup_done = envelope_ok(status, body)
                    follow_state = full_list_contains(account_b, account_a, "/follows/following",
                                                      "REM-AUTO-FOLLOW-CLEANUP-CHECK", observe=True)
                    if follow_state is True:
                        auto_follow_needs_cleanup = True
                        status, body, error = call(account_b, "DELETE", f"/follows/{account_a['user_id']}",
                                                   "REM-AUTO-FOLLOW-CLEANUP", "remove acceptance-created automatic follow")
                        auto_follow_cleanup_done = envelope_ok(status, body)
                        auto_follow_cleanup_done = full_list_contains(
                            account_b, account_a, "/follows/following", "REM-AUTO-FOLLOW-CLEANUP-VERIFY") == "PASS"
                    elif follow_state is False:
                        auto_follow_cleanup_done = True
                    full_list_contains(account_a, account_b, "/friendships", "REM-FRIEND-CLEANUP-VERIFY")
                safe_to_continue = pair_is_clear("REM-POST-ACCEPT-CLEANUP")

            if safe_to_continue:
                friend_request_attempted = True
                status, body, error = call(account_a, "POST", "/friendships/request", "REM-DECLINE-REQUEST",
                                           "send fresh request from A to B", {"addressee_id": account_b["user_id"]})
                safe_to_block = False
                if envelope_ok(status, body):
                    pending_request_created = True
                    status, body, error = call(account_b, "POST", "/friendships/decline", "REM-DECLINE",
                                               "B declines A request", {"requester_id": account_a["user_id"]})
                    if envelope_ok(status, body):
                        pending_request_created = False
                    full_list_contains(account_b, account_a, "/friendships/requests/received", "REM-DECLINE-VERIFY")
                    safe_to_block = pair_is_clear("REM-POST-DECLINE-CLEANUP")

                if safe_to_block:
                    block_was_attempted = True
                    status, body, error = call(account_a, "POST", f"/blocks/{account_b['user_id']}", "REM-BLOCK",
                                               "block B from clean baseline")
                    block_created = envelope_ok(status, body)
                    if envelope_ok(status, body):
                        full_list_contains(account_a, account_b, "/blocks", "REM-BLOCK-VERIFY", expected_present=True)
                        status, body, error = call(account_a, "DELETE", f"/blocks/{account_b['user_id']}", "REM-UNBLOCK",
                                                   "remove only block created by this run")
                        block_cleanup_done = envelope_ok(status, body)
                        full_list_contains(account_a, account_b, "/blocks", "REM-UNBLOCK-VERIFY")
                else:
                    record("REM-BLOCK-SKIP", "POST", "/blocks/{targetUserId}",
                           "only block after the request/accept states are verified clean", None, None, force="WAITING")
            else:
                record("REM-REL-CONTINUATION-SKIP", "POST", "/friendships/request",
                       "skip remaining mutations until accept cleanup is verified", None, None, force="WAITING")
        else:
            record("REM-REL-MUTATIONS-SKIP", "POST", "/friendships/request",
                   "skip mutations unless all A/B friendship, request, block, and follow lists are readable and clear",
                   None, None, force="WAITING")
    except Exception as exc:
        # Exception details are intentionally omitted; they can contain server or account data.
        record("REM-RUNNER-STOP", "LOCAL", "", "runner completed safely", None, None,
               error={"type": type(exc).__name__}, force="BLOCKED")
    finally:
        if sessions:
            account_a = sessions[0]
            account_b = sessions[1] if len(sessions) > 1 else None
            if account_a and profile_attempted:
                status, body, error = request(base, "PUT", "/users/me", account_a["access"], profile_payload)
                record("REM-PROFILE-CLEANUP", "PUT", "/users/me", "restore all baseline writable fields", status, body, error)
                status, body, error = request(base, "GET", "/users/me", account_a["access"])
                profile_cleanup_confirmed = record(
                    "REM-PROFILE-CLEANUP-VERIFY", "GET", "/users/me", "all baseline writable fields restored",
                    status, body, error, "PASS" if envelope_ok(status, body) and profile_matches(
                        result_data(body), profile_original, profile_original_present) else "FAIL") == "PASS"
            if account_a and account_b and (friend_request_attempted or block_was_attempted):
                # Only reverse mutations confirmed as created by this run; unknown outcomes remain for review.
                cleanup_ops = []
                if friendship_created and not friendship_cleanup_done:
                    cleanup_ops.append((account_a, "DELETE", f"/friendships/{account_b['user_id']}", None, "REM-FRIEND-CLEANUP"))
                if pending_request_created:
                    cleanup_ops.append((account_a, "DELETE", f"/friendships/requests/sent/{account_b['user_id']}", None, "REM-REQUEST-CLEANUP"))
                if block_created and not block_cleanup_done:
                    cleanup_ops.append((account_a, "DELETE", f"/blocks/{account_b['user_id']}", None, "REM-BLOCK-CLEANUP"))
                if auto_follow_needs_cleanup and not auto_follow_cleanup_done:
                    cleanup_ops.append((account_b, "DELETE", f"/follows/{account_a['user_id']}", None, "REM-AUTO-FOLLOW-CLEANUP"))
                for owner, method, path, payload, case_id in cleanup_ops:
                    status, body, error = request(base, method, path, owner["access"], payload)
                    code = "PASS" if envelope_ok(status, body) else "WAITING" if status in (404, 405) else "FAIL"
                    record(case_id, method, path, "remove only state confirmed created by this run", status, body, error, code)
                social_cleanup_confirmed = pair_is_clear("REM-FINAL-REL-CLEANUP")
                block_cleanup_confirmed = social_cleanup_confirmed if block_was_attempted else True
            for session in sessions:
                status, body, error = request(base, "POST", "/auth/logout", session["access"],
                                              {"device_id": session["device"]})
                record("REM-LOGOUT-" + session["alias"], "POST", "/auth/logout",
                       "logout test session", status, body, error)

    report = {
        "phase": "real-student-remaining",
        "classification": "student API smoke; not whole acceptance",
        "timestamp_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "source_sha": __import__("subprocess").run(["git", "rev-parse", "HEAD"], capture_output=True,
                                                       text=True, check=False).stdout.strip() or None,
        "host": urllib.parse.urlparse(base).hostname,
        "selected_accounts": [{"alias": s["alias"], "role": s["role"]} for s in sessions],
        "cases": cases,
        "summary": {state: sum(c["status"] == state for c in cases)
                    for state in ("PASS", "FAIL", "BLOCKED", "WAITING", "NOT RUN")},
        "profile_restored": profile_cleanup_confirmed,
        "social_cleanup_confirmed": social_cleanup_confirmed,
        "block_cleanup_confirmed": block_cleanup_confirmed,
        "cleanup_confirmed": (None if None in (profile_cleanup_confirmed, social_cleanup_confirmed, block_cleanup_confirmed)
                              else all(v is True for v in (profile_cleanup_confirmed, social_cleanup_confirmed, block_cleanup_confirmed))),
        "cleanup_scope": "profile and A/B relationship state; test sessions are logged out",
        "residual_side_effects": (["backend may retain inactive test-device registration metadata after logout"]
                                   + (["friendship/block notifications, if emitted, are not removed by relationship cleanup"]
                                      if friend_request_attempted or block_was_attempted else [])),
    }
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report["summary"], ensure_ascii=False, sort_keys=True))
    return 2 if failures or report["summary"]["BLOCKED"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
