"""Shared helpers for claude-config-cloud-sync scripts. Cross-platform, read-only helpers."""
import os
import re
from pathlib import Path


def find_claude_dir() -> Path:
    """Locate the Claude config directory (~/.claude or $CLAUDE_CONFIG_DIR)."""
    env = os.environ.get("CLAUDE_CONFIG_DIR")
    if env:
        p = Path(env).expanduser()
        if p.is_dir():
            return p
    p = Path.home() / ".claude"
    return p


def portable_items(claude_dir: Path):
    """Yield (label, path) for each portable item that exists.

    Portable = safe to sync across machines: skills, commands, memory dirs,
    global CLAUDE.md, settings.json. Never includes credentials/sessions/cache.
    """
    items = []
    for name in ("skills", "commands"):
        p = claude_dir / name
        if p.is_dir():
            items.append((name, p))
    # memory lives under projects/<id>/memory
    projects = claude_dir / "projects"
    if projects.is_dir():
        for proj in sorted(projects.iterdir()):
            mem = proj / "memory"
            if mem.is_dir():
                items.append((f"memory ({proj.name})", mem))
    for name in ("CLAUDE.md", "settings.json"):
        p = claude_dir / name
        if p.is_file():
            items.append((name, p))
    return items


# Files that must NEVER be included, and volatile things to skip.
SECRET_NAMES = {".credentials.json"}
EXCLUDE_DIRS = {
    "sessions", "todos", "shell-snapshots", "statsig", "logs", "ide",
    ".credentials", "cache",
}
EXCLUDE_GLOBS = ("*.log", "history*", "*cache*", ".DS_Store")

# Heuristic patterns that look like leaked secrets inside text files.
SECRET_PATTERNS = [
    (re.compile(r"sk-[A-Za-z0-9]{20,}"), "OpenAI-style key"),
    (re.compile(r"sk-ant-[A-Za-z0-9_-]{20,}"), "Anthropic key"),
    (re.compile(r'"?access_token"?\s*[:=]\s*"[^"]{12,}"'), "access_token"),
    (re.compile(r'"?refresh_token"?\s*[:=]\s*"[^"]{12,}"'), "refresh_token"),
    (re.compile(r'"?api[_-]?key"?\s*[:=]\s*"[^"]{12,}"', re.I), "api_key"),
    (re.compile(r'"?client[_-]?secret"?\s*[:=]\s*"[^"]{12,}"', re.I), "client_secret"),
    (re.compile(r"ghp_[A-Za-z0-9]{20,}"), "GitHub token"),
    (re.compile(r"eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"), "JWT"),
]


def scan_secrets(path: Path):
    """Scan a text file for secret-looking strings. Returns list of (label, snippet)."""
    hits = []
    try:
        text = path.read_text(encoding="utf-8", errors="ignore")
    except Exception:
        return hits
    for pat, label in SECRET_PATTERNS:
        for m in pat.finditer(text):
            snip = m.group(0)
            if len(snip) > 60:
                snip = snip[:57] + "..."
            hits.append((label, snip))
    return hits
