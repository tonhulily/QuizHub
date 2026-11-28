#!/usr/bin/env python3
"""Read-only profile/follow direction comparison; credentials stay on stdin."""

import argparse
import datetime as dt
import json
import re
import subprocess
import sys
import urllib.parse
import uuid
from pathlib import Path

from real_student_probe import add_case, default_base_url, envelope_ok, request

MAX_PAGES = 100


def relation_ids(body):
    data = body.get("data") if isinstance(body, dict) else None
    if not isinstance(data, dict):
        return False, False, set()
    items = data.get("items")
    pagination = data.get("pagination")
    if not isinstance(items, list) or not isinstance(pagination, dict):
        return False, False, set()
    has_next = pagination.get("has_next")
    after = pagination.get("after")
    if type(has_next) is not bool or (has_next and (after is None or str(after) == "")):
        return False, False, set()
    ids = set()
    for row in items:
        if not isinstance(row, dict) or type(row.get("user_id")) is not int:
            return False, False, set()
        ids.add(row["user_id"])
    return True, has_next, ids


def relation_consistency(profile_rel, stats_rel, listed):
    if (not isinstance(profile_rel, dict) or type(profile_rel.get("is_following")) is not bool
            or type(profile_rel.get("is_followed")) is not bool
            or not isinstance(stats_rel, dict) or type(stats_rel.get("following")) is not bool
            or type(stats_rel.get("followed_by")) is not bool):
        return None
    checks = [profile_rel["is_following"] == stats_rel["following"],
              profile_rel["is_followed"] == stats_rel["followed_by"]]
    if listed is not None:
        checks.append(stats_rel["following"] == listed)
    return all(checks)


def pinned_base(override):
    expected = default_base_url().rstrip("/")
    base = (override or expected).rstrip("/")
    parsed = urllib.parse.urlparse(base)
    if base != expected or parsed.scheme != "https" or not parsed.netloc or parsed.username or parsed.password:
        raise ValueError("API base must match configured HTTPS origin")
    return base


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output")
    parser.add_argument("--self-check", action="store_true")
    args = parser.parse_args()
    if args.self_check:
        assert relation_ids({"data": {"items": [{"user_id": 2}],
                                     "pagination": {"has_next": False}}}) == (True, False, {2})
        assert relation_ids({"data": {"items": [{"id": 2}],
                                     "pagination": {"has_next": False}}})[0] is False
        assert relation_ids({"data": {"items": [],
                                     "pagination": {"has_next": True}}})[0] is False
        assert relation_consistency({"is_following": True, "is_followed": False},
                                    {"following": True, "followed_by": False}, True) is True
        assert relation_consistency({"is_following": True, "is_followed": False},
                                    {"following": False, "followed_by": True}, False) is False
        assert relation_consistency({}, {}, None) is None
        assert pinned_base(None).startswith("https://")
        try:
            pinned_base("https://example.invalid/api/v1")
            raise AssertionError("foreign origin was accepted")
        except ValueError:
            pass
        redacted = []
        add_case(redacted, "REDACTION", "GET", "/users/me", "shape only", 200,
                 {"code": "1000", "data": {"email": "private@example.test", "access_token": "secret"}})
        assert "private@example.test" not in json.dumps(redacted) and "secret" not in json.dumps(redacted)
        print("self-check PASS")
        return 0
    if not args.output:
        parser.error("--output is required for a live read-only probe")

    try:
        supplied = json.load(sys.stdin)
        accounts = supplied["accounts"]
        base = pinned_base(supplied.get("base_url"))
        if (not isinstance(accounts, list) or len(accounts) != 2
                or [a.get("alias") for a in accounts if isinstance(a, dict)] != ["son", "nam"]
                or any(not isinstance(a, dict) or not isinstance(a.get("email"), str)
                       or not isinstance(a.get("password"), str) for a in accounts)):
            raise ValueError
    except Exception:
        print("input BLOCKED", file=sys.stderr)
        return 2

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    cases, sessions, failures = [], [], []

    def record(case_id, method, path, expected, status, body, error=None, force=None, booleans=None):
        safe = re.sub(r"(?<=/)\d+(?=/|$)", "{id}", path)
        if force is None and method.upper() == "GET" and status in (404, 405):
            force = "WAITING"
        outcome = add_case(cases, case_id, method, safe, expected, status, body, error, force)
        if booleans is not None:
            cases[-1]["observed_booleans"] = booleans
        if outcome == "FAIL":
            failures.append(case_id)
        return outcome

    def full_following(session, target_id, alias):
        after, seen, contains = None, set(), False
        last_status = last_body = last_error = None
        for page_no in range(MAX_PAGES):
            path = "/follows/following?limit=50"
            if after is not None:
                path += "&" + urllib.parse.urlencode({"after": after})
            status, body, error = request(base, "GET", path, session["access"])
            record(f"FOLLOW-{alias}-LIST-PAGE-{page_no+1}", "GET", "/follows/following", "recognized complete following page", status, body, error)
            last_status, last_body, last_error = status, body, error
            if not envelope_ok(status, body):
                break
            recognized, has_next, ids = relation_ids(body)
            if not recognized:
                break
            contains = contains or target_id in ids
            if not has_next:
                record(f"FOLLOW-{alias}-LIST-COMPLETE", "GET", "/follows/following", "all pages read; exact target membership known",
                       status, body, error, "PASS")
                return contains
            cursor = str(body["data"]["pagination"]["after"])
            if cursor in seen:
                break
            seen.add(cursor)
            after = cursor
        record(f"FOLLOW-{alias}-LIST-COMPLETE", "GET", "/follows/following", "complete recognized pagination required",
               last_status, last_body, last_error, "WAITING")
        return None

    try:
        for account in accounts:
            device_id = "qa-follow-read-" + uuid.uuid4().hex
            status, body, error = request(base, "POST", "/auth/login", payload={
                "email": account["email"], "password": account["password"], "device_id": device_id,
                "platform": "ANDROID", "device_name": "QuizHub QA read-only follow probe",
                "os_version": "QA", "app_version": "QA",
            })
            record("AUTH-" + account["alias"], "POST", "/auth/login", "authorized student login", status, body, error)
            data = body.get("data") if isinstance(body, dict) else None
            token = data.get("access_token") if isinstance(data, dict) else None
            if not envelope_ok(status, body) or not isinstance(token, str):
                raise RuntimeError("login unavailable")
            session = {"alias": account["alias"], "access": token, "device": device_id}
            sessions.append(session)
            status, body, error = request(base, "GET", "/users/me", token)
            record("IDENTITY-" + account["alias"], "GET", "/users/me", "student identity with numeric user ID", status, body, error)
            profile = body.get("data") if isinstance(body, dict) else None
            if not envelope_ok(status, body) or not isinstance(profile, dict) or profile.get("role") != "STUDENT" or type(profile.get("user_id")) is not int:
                raise RuntimeError("student identity unavailable")
            session["user_id"] = profile["user_id"]
            session["role"] = "STUDENT"
        if sessions[0]["user_id"] == sessions[1]["user_id"]:
            raise RuntimeError("accounts resolve to same identity")

        for viewer, target in ((sessions[0], sessions[1]), (sessions[1], sessions[0])):
            target_id = target["user_id"]
            profile_path = f"/users/{target_id}"
            profile_status, profile_body, profile_error = request(base, "GET", profile_path, viewer["access"])
            record("PROFILE-" + viewer["alias"] + "-TO-" + target["alias"], "GET", "/users/{id}",
                   "public target profile relationship fields", profile_status, profile_body, profile_error)
            profile_data = profile_body.get("data") if isinstance(profile_body, dict) else None
            profile_rel = profile_data.get("relationships") if isinstance(profile_data, dict) else None

            stats_path = f"/users/{target_id}/relationship-stats"
            stats_status, stats_body, stats_error = request(base, "GET", stats_path, viewer["access"])
            record("STATS-" + viewer["alias"] + "-TO-" + target["alias"], "GET", "/users/{id}/relationship-stats",
                   "viewer-relative following/followed_by booleans", stats_status, stats_body, stats_error)
            stats_data = stats_body.get("data") if isinstance(stats_body, dict) else None
            stats_rel = stats_data.get("relationship_with_me") if isinstance(stats_data, dict) else None
            listed = full_following(viewer, target_id, viewer["alias"])

            profile_stats = relation_consistency(profile_rel, stats_rel, None)
            profile_stats_result = ("WAITING" if profile_stats is None or not envelope_ok(profile_status, profile_body)
                                    or not envelope_ok(stats_status, stats_body)
                                    else "PASS" if profile_stats else "FAIL")
            rel = profile_rel if isinstance(profile_rel, dict) else {}
            stat = stats_rel if isinstance(stats_rel, dict) else {}
            record("PROFILE-STATS-INVARIANT-" + viewer["alias"] + "-TO-" + target["alias"], "GET", "/users/{id}",
                   "profile.is_following=stats.following; profile.is_followed=stats.followed_by",
                   stats_status, stats_body, stats_error, profile_stats_result,
                   {"profile_is_following": rel.get("is_following") if type(rel.get("is_following")) is bool else None,
                    "profile_is_followed": rel.get("is_followed") if type(rel.get("is_followed")) is bool else None,
                    "stats_following": stat.get("following") if type(stat.get("following")) is bool else None,
                    "stats_followed_by": stat.get("followed_by") if type(stat.get("followed_by")) is bool else None})
            stats_following = stats_rel.get("following") if isinstance(stats_rel, dict) else None
            list_result = ("WAITING" if listed is None or type(stats_following) is not bool
                           or not envelope_ok(stats_status, stats_body)
                           else "PASS" if stats_following == listed else "FAIL")
            record("STATS-FOLLOWLIST-INVARIANT-" + viewer["alias"] + "-TO-" + target["alias"], "GET", "/follows/following",
                   "relationship-stats.following equals exact full following-list membership",
                   stats_status, stats_body, stats_error, list_result,
                   {"stats_following": stats_following if type(stats_following) is bool else None,
                    "following_list_contains_target": listed})
    except Exception as exc:
        record("RUNNER-STOP", "LOCAL", "", "runner completed safely", None, None,
               error={"type": type(exc).__name__}, force="BLOCKED")
    finally:
        for session in sessions:
            status, body, error = request(base, "POST", "/auth/logout", session["access"],
                                          {"device_id": session["device"]})
            record("LOGOUT-" + session["alias"], "POST", "/auth/logout", "logout probe-created session", status, body, error)

    try:
        source_sha = subprocess.run(["git", "rev-parse", "HEAD"], capture_output=True,
                                    text=True, timeout=2, check=True).stdout.strip()
    except Exception:
        source_sha = None
    counts = {state: sum(case["status"] == state for case in cases)
              for state in ("PASS", "FAIL", "BLOCKED", "WAITING", "NOT RUN")}
    report = {"phase": "follow-direction-read-only", "classification": "authenticated GET consistency probe; no social mutations",
              "timestamp_utc": dt.datetime.now(dt.timezone.utc).isoformat(), "source_sha": source_sha,
              "host": urllib.parse.urlparse(base).hostname,
              "selected_accounts": [{"alias": s["alias"], "role": s["role"]} for s in sessions],
              "cases": cases, "summary": counts,
              "residual_side_effects": ["backend may retain inactive test-device registration metadata after logout"]}
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(counts, sort_keys=True))
    return 1 if failures or counts["BLOCKED"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
