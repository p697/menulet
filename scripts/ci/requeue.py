#!/usr/bin/env python3
"""Ask again for a cloud Mac when GitHub has none to give.

A job that finds no free `xcode-27` machine is offered again only every five minutes, and cancelled after fifteen. A new
attempt is offered at once, so a job still waiting after WAIT seconds is cancelled and put back in line. Only the wait for
a machine is repeated: a job that has started is never touched, and a test that fails stays failed.

Usage: requeue.py OWNER/REPO COMMIT WORKFLOW.yml...
"""
import json
import subprocess
import sys
import time

WAIT = 20           # Seconds a job may stand in line: a free machine is given within five, or not for minutes.
MOST = 20           # Times one run is put back.
LONGEST = 25 * 60   # Seconds before giving up altogether.
UNSEEN = 90         # Seconds for the runs of a commit to appear.


def gh(*arguments):
    """The answer, or None when GitHub or the network fails; the next round asks again."""
    result = subprocess.run(["gh", "api", *arguments], capture_output=True, text=True)
    if result.returncode:
        print("  gh:", (result.stderr or result.stdout).strip()[:200], flush=True)
        return None
    return json.loads(result.stdout) if result.stdout.strip() else {}


def next_step(run, jobs, waited):
    """What a run needs: 'done', 'wait', 'cancel' to leave the line, or 'rerun' to join it again."""
    if run["status"] == "completed":
        # Nobody ever worked on a job without a runner: it was cancelled in line, by GitHub or by this script.
        starved = [job for job in jobs if job["conclusion"] in ("cancelled", "failure") and not job.get("runner_name")]
        real = [job for job in jobs if job["conclusion"] not in ("success", "skipped") and job not in starved]
        return "rerun" if starved and not real else "done"
    if any(job["status"] == "in_progress" for job in jobs):
        return "started"
    return "cancel" if jobs and waited > WAIT else "wait"


def main(repository, commit, workflows):
    began = time.time()
    line, times = {}, {name: 0 for name in workflows}
    left = set(workflows)
    while left and time.time() - began < LONGEST:
        for name in sorted(left):
            found = gh(f"repos/{repository}/actions/workflows/{name}/runs?head_sha={commit}&per_page=1")
            if found is None:
                continue
            if not found["workflow_runs"]:
                if time.time() - began > UNSEEN:
                    left.discard(name)
                continue
            run = found["workflow_runs"][0]
            answer = gh(f"repos/{repository}/actions/runs/{run['id']}/jobs")
            if answer is None:
                continue
            since = line.setdefault((name, run["run_attempt"]), time.time())
            step = next_step(run, answer["jobs"], time.time() - since)
            if step in ("done", "started"):
                print(f"{name}: {step} after {times[name]} more tries, {time.time() - began:.0f} s", flush=True)
                left.discard(name)
            elif step == "cancel" and times[name] < MOST:
                gh("-X", "POST", f"repos/{repository}/actions/runs/{run['id']}/cancel")
            elif step == "rerun" and times[name] < MOST:
                times[name] += 1
                print(f"{name}: no machine, asking again", flush=True)
                gh("-X", "POST", f"repos/{repository}/actions/runs/{run['id']}/rerun-failed-jobs")
        time.sleep(5)
    if left:
        print("Still without a machine:", ", ".join(sorted(left)))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
