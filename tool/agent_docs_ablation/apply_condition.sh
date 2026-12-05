#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
cond="${1:?condition a|b|c}"
cd "$root"
case "$cond" in
  a)
    git checkout HEAD -- AGENTS.md .agents .claude .codex plugins/rust_api/CLAUDE.md
    echo "applied condition a (HEAD agent text)"
    ;;
  b|c)
    src="$root/tool/agent_docs_ablation/conditions/$cond"
    [[ -d "$src" ]] || { echo "missing $src" >&2; exit 1; }
    rm -rf "$root/.agents"
    cp "$src/AGENTS.md" "$root/AGENTS.md"
    cp -a "$src/.agents" "$root/.agents"
    rm -rf "$root/.claude" "$root/.codex"
    cp -a "$src/.claude" "$root/.claude"
    cp -a "$src/.codex" "$root/.codex"
    cp "$src/CLAUDE.md" "$root/plugins/rust_api/CLAUDE.md"
    echo "applied condition $cond"
    ;;
  *)
    echo "unknown condition: $cond" >&2
    exit 64
    ;;
esac
du -sh AGENTS.md .agents 2>/dev/null || true
