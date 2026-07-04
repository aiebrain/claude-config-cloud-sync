"""Stage portable Claude config items and zip them for manual cloud upload.

Excludes credentials and volatile files. Adds a RESTORE-README.txt.

Usage:
    python make_backup_zip.py [--claude-dir PATH] [--out PATH]
"""
import argparse
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import (  # noqa: E402
    find_claude_dir, portable_items, SECRET_NAMES, EXCLUDE_DIRS, EXCLUDE_GLOBS,
)

RESTORE = """CLAUDE CONFIG BACKUP - restore instructions
============================================

Contents: portable Claude Code config only (skills, commands, memory,
CLAUDE.md, settings.json). Credentials and session/cache/log files are
intentionally EXCLUDED.

To restore on a new machine:
1. Unzip.
2. Copy each item into your ~/.claude/ (Windows: C:\\Users\\<you>\\.claude\\)
   keeping the same folder structure.
3. The memory path uses a project-id folder (e.g. C--Users-a). Rename it to
   match the new machine's username if different (e.g. C--Users-kim).
4. Start Claude Code -> log in (credentials were not included, so re-login).
5. Re-add any plugin marketplaces if you used them.
"""


def is_excluded(path: Path, root: Path) -> bool:
    if path.name in SECRET_NAMES:
        return True
    parts = set(path.relative_to(root).parts)
    if parts & EXCLUDE_DIRS:
        return True
    for g in EXCLUDE_GLOBS:
        if path.match(g):
            return True
    return False


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--claude-dir", type=Path, default=None)
    ap.add_argument("--out", type=Path, default=Path.home() / "Downloads" / "claude-backup.zip")
    args = ap.parse_args()

    claude_dir = args.claude_dir or find_claude_dir()
    if not claude_dir.is_dir():
        print(f"[!] Claude config dir not found: {claude_dir}")
        sys.exit(1)

    items = portable_items(claude_dir)
    if not items:
        print("[!] Nothing portable to back up.")
        sys.exit(1)

    out = args.out
    out.parent.mkdir(parents=True, exist_ok=True)

    added = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for label, p in items:
            if p.is_file():
                if is_excluded(p, claude_dir):
                    continue
                z.write(p, p.relative_to(claude_dir).as_posix())
                added += 1
            else:
                for f in p.rglob("*"):
                    if f.is_file() and not is_excluded(f, claude_dir):
                        z.write(f, f.relative_to(claude_dir).as_posix())
                        added += 1
        z.writestr("RESTORE-README.txt", RESTORE)

    size_kb = out.stat().st_size / 1024
    print(f"Created: {out}")
    print(f"Files:   {added}  ({size_kb:.1f} KB)")
    print("\nUpload this zip to your cloud (drag it into drive.google.com etc.).")
    print("Excluded: .credentials.json, sessions/, cache/, logs/ (kept off the cloud).")


if __name__ == "__main__":
    main()
