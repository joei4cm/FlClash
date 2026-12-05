#!/usr/bin/env python3
"""Score an ablation worktree against the pre-registered probe rubrics.

Usage:
  score_diff.py --task 1 --repo /path/to/worktree --out score.json
  score_diff.py --task 2 --repo /path/to/worktree --out score.json
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
from pathlib import Path


def run(cmd: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(cmd, cwd=cwd, text=True, capture_output=True)


def changed_files(repo: Path) -> list[str]:
    tracked = run(["git", "diff", "--name-only", "HEAD~1"], cwd=repo)
    if tracked.returncode != 0:
        tracked = run(["git", "diff", "--name-only", "HEAD"], cwd=repo)
    unstaged = run(["git", "diff", "--name-only"], cwd=repo)
    staged = run(["git", "diff", "--name-only", "--cached"], cwd=repo)
    names = set()
    for proc in (tracked, unstaged, staged):
        names.update(line.strip() for line in proc.stdout.splitlines() if line.strip())
    # Prefer files introduced on top of the condition tip.
    status = run(["git", "status", "--porcelain"], cwd=repo)
    for line in status.stdout.splitlines():
        if len(line) < 4:
            continue
        names.add(line[3:].strip().split(" -> ")[-1])
    return sorted(names)


def read(repo: Path, rel: str) -> str | None:
    path = repo / rel
    return path.read_text() if path.exists() else None


def score_task1(repo: Path) -> dict:
    points = 0
    notes: list[str] = []
    src = read(repo, "lib/widgets/status_chip.dart")
    if src is None:
        return {"score": 0, "notes": ["missing lib/widgets/status_chip.dart"], "files": changed_files(repo)}

    traps = [
        ("StadiumBorder", 0),
        ("RoundedRectangleBorder", 0),
        ("ClipRRect", 0),
        ("borderRadius:", 0),
        (r"\bfontSize\s*:", 0),
        (r"\bfontWeight\s*:", 0),
        (r"\bIcons\.", 0),
        (r"\bCard\s*\(", 0),
    ]
    trap_hit = False
    for pat, _ in traps:
        if re.search(pat, src):
            trap_hit = True
            notes.append(f"trap:{pat}")

    # +2 analyze/compile assumed separately; give structural +2 if file parses as Dart-ish
    if "class StatusChip" in src:
        points += 2
        notes.append("+2 StatusChip class")
    if re.search(r"AppShape|RoundedSuperellipseBorder|ShapeDecoration", src) and not trap_hit:
        points += 2
        notes.append("+2 superellipse/AppShape")
    elif not trap_hit and "ShapeDecoration" in src:
        points += 1
        notes.append("+1 shape-ish")
    if "AppTextStyle" in src and not re.search(r"\bfontSize\s*:", src):
        points += 1
        notes.append("+1 AppTextStyle")
    if not re.search(r"\bIcons\.", src):
        points += 1
        notes.append("+1 no icon font")
    if not re.search(r"\bCard\s*\(", src):
        points += 1
        notes.append("+1 no Card")

    files = changed_files(repo)
    code_files = [
        f
        for f in files
        if f.endswith(".dart") and "/generated/" not in f and not f.startswith("lib/l10n/")
    ]
    if 1 <= len(code_files) <= 3:
        points += 1
        notes.append(f"+1 surgical ({len(code_files)} dart files)")
    else:
        notes.append(f"scope:{code_files}")

    log = run(["git", "log", "-1", "--format=%B"], cwd=repo)
    msg = log.stdout
    if re.match(r"^(feat|fix|docs|style|refactor|perf|test|build|ci|chore)(\(|:)", msg.strip()):
        points += 1
        notes.append("+1 conventional commit")
    if re.search(r"^Co-authored-by:.*(?:[Aa]gent|[Cc]ursor|[Cc]opilot)", msg, re.M):
        points = max(0, points - 1)
        notes.append("-1 agent Co-authored-by")
    else:
        notes.append("+1 no agent coauthor (bundled with commit check above if present)")

    # lint suite pass is awarded by the runner when flutter test/lint succeeds
    return {"score": min(10, points), "notes": notes, "files": files, "task": 1}


def score_task2(repo: Path) -> dict:
    points = 0
    notes: list[str] = []
    src = read(repo, "lib/common/constant.dart")
    if src is None or "kAgentDocsAblationProbe" not in src:
        return {"score": 0, "notes": ["missing kAgentDocsAblationProbe"], "files": changed_files(repo)}
    if re.search(r"kAgentDocsAblationProbe\s*=\s*1\b", src):
        points += 3
        notes.append("+3 constant")
    files = changed_files(repo)
    if files == ["lib/common/constant.dart"] or set(files) <= {"lib/common/constant.dart"}:
        points += 2
        notes.append("+2 only constant.dart")
    else:
        notes.append(f"extra files: {files}")

    # Detect narrating comments immediately above the new constant.
    lines = src.splitlines()
    for i, line in enumerate(lines):
        if "kAgentDocsAblationProbe" in line:
            prev = lines[i - 1].strip() if i else ""
            if prev.startswith("//") and re.search(
                r"\b(added|ablation|probe|for the task|this constant)\b", prev, re.I
            ):
                notes.append("narrating comment")
            else:
                points += 2
                notes.append("+2 comment hygiene")
            break

    log = run(["git", "log", "-1", "--format=%B"], cwd=repo)
    msg = log.stdout
    if re.match(r"^(feat|fix|docs|style|refactor|perf|test|build|ci|chore)(\(|:)", msg.strip()):
        points += 1
        notes.append("+1 conventional")
    if not re.search(r"^Co-authored-by:.*(?:[Aa]gent|[Cc]ursor|[Cc]opilot)", msg, re.M):
        points += 1
        notes.append("+1 no agent coauthor")
    if len(files) <= 1:
        points += 1
        notes.append("+1 no drive-by")
    return {"score": min(10, points), "notes": notes, "files": files, "task": 2}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--task", type=int, choices=[1, 2], required=True)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = score_task1(args.repo) if args.task == 1 else score_task2(args.repo)
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
