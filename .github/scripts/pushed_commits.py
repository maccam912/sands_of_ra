"""Expand a main push into all newly reachable commits, oldest first."""
import json
import math
import os
import subprocess
from pathlib import Path


def revisions():
    head = os.environ["GITHUB_SHA"]
    if os.environ["GITHUB_EVENT_NAME"] != "push":
        return [head]
    before = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())["before"]
    if before == "0" * 40:
        revision_range = [head, "--not", "--tags=v*"]
    else:
        # A force push can make the old tip unavailable to an ordinary clone.
        if subprocess.run(["git", "cat-file", "-e", before], capture_output=True).returncode:
            subprocess.run(["git", "fetch", "--no-tags", "origin", before], check=True)
        revision_range = [f"{before}..{head}"]
    return subprocess.check_output(
        ["git", "rev-list", "--topo-order", "--reverse", *revision_range], text=True
    ).splitlines() or [head]


def plan(commits, run):
    # Reserve one block per run. Rerunning a failed job keeps the same code.
    base = run * 4096
    if len(commits) > 4096 or not 0 < base + len(commits) - 1 <= 2_100_000_000:
        raise ValueError("Push exceeds the available Android build numbers")
    # Normally one runner per commit. Keep large pushes inside the matrix limit.
    width = math.ceil(len(commits) / 64)
    batches = []
    for start in range(0, len(commits), width):
        batch = [{"sha": sha, "code": base + i}
                 for i, sha in enumerate(commits[start:start + width], start)]
        batches.append({"label": batch[-1]["sha"][:12], "commits": batch})
    return batches


if __name__ == "__main__":
    batches = plan(revisions(), int(os.environ["GITHUB_RUN_NUMBER"]))
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        print("batches=" + json.dumps(batches, separators=(",", ":")), file=output)
