"""List portable Claude config items and scan them for leaked secrets.

Read-only. Safe to run anytime. Prints an inventory and any secret warnings so a
human can decide what is safe to upload before packaging or linking.

Usage:
    python inventory_and_scan.py [--claude-dir PATH]
"""
import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import find_claude_dir, portable_items, scan_secrets  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--claude-dir", type=Path, default=None)
    args = ap.parse_args()

    claude_dir = args.claude_dir or find_claude_dir()
    if not claude_dir.is_dir():
        print(f"[!] Claude config dir not found: {claude_dir}")
        sys.exit(1)

    print(f"Claude config dir: {claude_dir}\n")
    items = portable_items(claude_dir)
    if not items:
        print("[!] No portable items found (skills/commands/memory/CLAUDE.md/settings.json).")
        sys.exit(1)

    print("Portable items to sync:")
    for label, p in items:
        kind = "dir" if p.is_dir() else "file"
        rel = p.relative_to(claude_dir)
        print(f"  - {label:24s} {kind:4s}  {rel}")

    # Scan text-ish files for secrets.
    print("\nSecret scan:")
    any_hits = False
    for label, p in items:
        targets = []
        if p.is_file():
            targets = [p]
        else:
            for f in p.rglob("*"):
                if f.is_file() and f.suffix.lower() in (".json", ".md", ".txt", ".yaml", ".yml", ".env"):
                    targets.append(f)
        for f in targets:
            hits = scan_secrets(f)
            if hits:
                any_hits = True
                print(f"  [!] {f}")
                for kind, snip in hits:
                    print(f"        {kind}: {snip}")
    if not any_hits:
        print("  OK - no secret-looking strings found in portable items.")
    else:
        print("\n  ^ Review the flagged files. Remove secrets or exclude the file before uploading.")

    print("\nAlways excluded (never uploaded): .credentials.json, sessions/, cache/, logs/, etc.")


if __name__ == "__main__":
    main()
