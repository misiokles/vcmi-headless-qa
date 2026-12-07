#!/usr/bin/env python3
"""Read the weekly audit's verified engine SHA from public GitHub job metadata."""
import argparse
from datetime import datetime, timedelta, timezone
import json
import re
import sys
import urllib.parse
import urllib.request

API = "https://api.github.com/repos/misiokles/vcmi-mods-audit"
PIN = re.compile(r"Engine pin ([0-9a-f]{40})")


def get_json(path):
    request = urllib.request.Request(
        API + path,
        headers={"Accept": "application/vnd.github+json",
                 "User-Agent": "VCMI-Headless-QA-Pin",
                 "X-GitHub-Api-Version": "2022-11-28"})
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def resolve(now, get=get_json):
    monday = (now - timedelta(days=now.weekday())).replace(
        hour=0, minute=0, second=0, microsecond=0)
    query = urllib.parse.urlencode(dict(branch="main", event="schedule",
                                       status="success", per_page=20))
    runs = get("/actions/workflows/vcmi-mods-full.yml/runs?" + query)["workflow_runs"]
    for run in sorted(runs, key=lambda x: x["created_at"], reverse=True):
        started = datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))
        if not monday <= started <= now:
            continue
        if not (run["head_branch"] == "main" and run["event"] == "schedule"
                and run["status"] == "completed" and run["conclusion"] == "success"):
            continue
        run_id = int(run["id"])
        jobs = get(f"/actions/runs/{run_id}/jobs?filter=latest&per_page=100")["jobs"]
        pins = []
        for job in jobs:
            match = PIN.fullmatch(job["name"])
            if (match and job["status"] == "completed"
                    and job["conclusion"] == "success"
                    and job["run_id"] == run_id):
                pins.append(match.group(1))
        if len(pins) != 1:
            raise RuntimeError(f"Audit {run_id} has no unique verified engine pin")
        return pins[0], run_id
    raise RuntimeError("No successful scheduled main audit for this UTC week; refusing unpinned build")


def self_test():
    now = datetime(2026, 12, 14, 14, tzinfo=timezone.utc)
    sha = "a" * 40
    base = dict(id=42, head_branch="main", event="schedule",
                status="completed", conclusion="success",
                created_at="2026-12-14T06:30:00Z")
    job = dict(name="Engine pin " + sha, status="completed",
               conclusion="success", run_id=42)

    def fake(runs, jobs):
        return lambda path: {"jobs": jobs} if "/jobs?" in path else {"workflow_runs": runs}

    assert resolve(now, fake([base], [job])) == (sha, 42)
    for runs, jobs in [
        ([dict(base, created_at="2026-12-07T06:30:00Z")], [job]),
        ([dict(base, head_branch="qa-infra-2")], [job]),
        ([dict(base, event="workflow_dispatch")], [job]),
        ([dict(base, conclusion="failure")], [job]),
        ([base], [dict(job, conclusion="failure")]),
        ([base], [dict(job, run_id=43)]),
        ([base], [dict(job, name="Engine pin broken")]),
        ([base], [job, job]),
        ([base], []),
    ]:
        try:
            resolve(now, fake(runs, jobs))
        except RuntimeError:
            pass
        else:
            raise AssertionError("Invalid or stale audit pin accepted")
    print("PASS: verified weekly pin, stale/failed/manual/experimental audits rejected, ambiguous pins rejected")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    sha, run_id = resolve(datetime.now(timezone.utc))
    print(f"Using public audit run {run_id}", file=sys.stderr)
    print(sha)


if __name__ == "__main__":
    main()
