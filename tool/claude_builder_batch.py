"""Run the owner-approved Claude builder workflow (.github/workflows/claude-builder.yml) from a shell.

Claude content builder plan §3. Every action runs in the supabase-production-deployment
environment, so each run waits for an approval. This helper never approves on its own: pass
--owner-said with the owner's exact words from chat (the approval comment quotes them), or leave
it out and someone approves the printed run in GitHub. Every submit needs its own owner yes
naming the batch and its cost; status and results of a batch the owner approved may reuse it.

    python tool/claude_builder_batch.py submit content/builds/<slug>/requests/<file>.json --owner-said "Yes, send ..."
    python tool/claude_builder_batch.py status <batch> [--owner-said "..."]
    python tool/claude_builder_batch.py wait <batch> <outdir> [--owner-said "..."] [--every 240]
        (status every --every seconds until the batch ends, then results, downloading the
         claude-batch-results artifact - results.jsonl and summary.json - into <outdir>;
         then: python tool/claude_builder.py import <build> --results <outdir>/results.jsonl
               --summary <outdir>/summary.json)

Needs the GitHub CLI (gh), signed in as the repository owner. Prints no secrets.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import time

WORKFLOW = "claude-builder.yml"
PROJECT_REF = "xzvkdwebtbxlrxagtzlv"


def gh(*args: str, check: bool = True) -> str:
    done = subprocess.run(["gh", *args], capture_output=True, text=True, encoding="utf-8")
    if check and done.returncode != 0:
        raise SystemExit(f"gh {' '.join(args[:3])}: {done.stderr.strip()}")
    return done.stdout


def repo() -> str:
    return gh("repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner").strip()


def dispatch(action: str, **inputs: str) -> str:
    before = gh("run", "list", "--workflow", WORKFLOW, "--limit", "1", "--json", "databaseId", "--jq", ".[0].databaseId").strip()
    fields = ["-f", f"action={action}", "-f", f"confirm_project_ref={PROJECT_REF}"]
    for key, value in inputs.items():
        fields += ["-f", f"{key}={value}"]
    gh("workflow", "run", WORKFLOW, "--ref", "main", *fields)
    for _ in range(30):
        time.sleep(3)
        run = gh("run", "list", "--workflow", WORKFLOW, "--limit", "1", "--json", "databaseId", "--jq", ".[0].databaseId").strip()
        if run and run != before:
            return run
    raise SystemExit("the dispatched run did not appear")


def approve(run: str, comment: str) -> None:
    """Approve the run's pending environment, quoting the owner."""
    for _ in range(40):
        pending = json.loads(gh("api", f"repos/{repo()}/actions/runs/{run}/pending_deployments") or "[]")
        if pending:
            env_id = str(pending[0]["environment"]["id"])
            gh("api", "-X", "POST", f"repos/{repo()}/actions/runs/{run}/pending_deployments",
               "-F", f"environment_ids[]={env_id}", "-f", "state=approved", "-f", f"comment={comment}")
            return
        time.sleep(3)
    raise SystemExit(f"run {run}: no pending approval appeared")


def run_action(action: str, owner_said: str | None, what: str, **inputs: str) -> str:
    run = dispatch(action, **inputs)
    if owner_said:
        approve(run, f"{action} for {what}: owner said \"{owner_said}\"")
    else:
        print(f"run {run} waits for approval in GitHub (no --owner-said given)", flush=True)
    subprocess.run(["gh", "run", "watch", run, "--exit-status"], capture_output=True)
    return run


def log(run: str) -> str:
    return gh("run", "view", run, "--log", check=False)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("submit")
    p.add_argument("request_file")
    p.add_argument("--owner-said", required=True, help="the owner's exact words approving this batch and its cost")
    for name in ("status", "results"):
        p = sub.add_parser(name)
        p.add_argument("batch")
        p.add_argument("--owner-said")
    p = sub.add_parser("wait")
    p.add_argument("batch")
    p.add_argument("outdir")
    p.add_argument("--owner-said")
    p.add_argument("--every", type=int, default=240)
    p.add_argument("--tries", type=int, default=40)
    args = parser.parse_args(argv)

    if args.command == "submit":
        run = run_action("submit", args.owner_said, args.request_file, request_file=args.request_file)
        m = re.search(r'"batch":\s*"([0-9a-f-]{36})"', log(run))
        print(f"run {run}; batch {m.group(1) if m else '(not found in the log)'}")
        return 0 if m else 1
    if args.command in ("status", "results"):
        run = run_action(args.command, args.owner_said, f"batch {args.batch}", batch=args.batch)
        m = re.search(r'"processing_status":\s*"([a-z_]+)"', log(run))
        print(f"run {run}; processing_status {m.group(1) if m else '?'}")
        return 0
    for _ in range(args.tries):
        run = run_action("status", args.owner_said, f"batch {args.batch}", batch=args.batch)
        m = re.search(r'"processing_status":\s*"([a-z_]+)"', log(run))
        status = m.group(1) if m else "?"
        print(f"{time.strftime('%H:%M')} {status}", flush=True)
        if status == "ended":
            run = run_action("results", args.owner_said, f"batch {args.batch}", batch=args.batch)
            subprocess.run(["gh", "run", "download", run, "-n", "claude-batch-results", "-D", args.outdir], check=True)
            print(f"results in {args.outdir}")
            return 0
        time.sleep(args.every)
    print("gave up: the batch has not ended")
    return 1


if __name__ == "__main__":
    sys.exit(main())
