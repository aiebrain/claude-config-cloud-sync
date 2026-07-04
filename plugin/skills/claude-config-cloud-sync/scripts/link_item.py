"""Move a portable Claude config item into a cloud folder and replace the
original with a symlink/junction so edits auto-sync across machines.

Safe by design:
  1. If the cloud copy already exists (another PC synced it), adopt it.
     Otherwise copy the local item into the cloud folder.
  2. Back up the original to <name>.bak-<timestamp> (never deleted by this script).
  3. Create the link (Windows: symlink, else junction fallback for dirs).
  4. Verify the link resolves. On any failure, restore the backup.

Usage:
    python link_item.py --source "~/.claude/skills" --cloud-dir "G:/My Drive/claude-sync" [--stamp 20260704-1200]

--stamp lets the caller pass a timestamp string for the .bak suffix (scripts
here avoid reading the clock so behavior is reproducible). If omitted, "backup"
is used; re-running is still safe because it refuses to overwrite an existing .bak.
"""
import argparse
import os
import shutil
import sys
from pathlib import Path


def make_link(target: Path, link_path: Path):
    """Create a link at link_path that points to target. Returns method used."""
    is_dir = target.is_dir()
    # First choice on every OS: a real symlink.
    try:
        os.symlink(str(target), str(link_path), target_is_directory=is_dir)
        return "symlink"
    except (OSError, NotImplementedError) as e:
        sym_err = e
    # Windows fallback for directories: junction (no admin needed).
    if os.name == "nt" and is_dir:
        import _winapi
        _winapi.CreateJunction(str(target), str(link_path))
        return "junction"
    # Windows fallback for files: hardlink if on the same volume.
    if os.name == "nt" and not is_dir:
        try:
            os.link(str(target), str(link_path))
            return "hardlink"
        except OSError:
            pass
    raise RuntimeError(
        f"Could not create a link ({sym_err}). On Windows, enable Developer Mode "
        f"for file symlinks, or keep single files (settings.json/CLAUDE.md) in the backup zip instead."
    )


def verify_link(link_path: Path, target: Path) -> bool:
    if not (link_path.is_symlink() or link_path.exists()):
        return False
    try:
        return Path(os.path.realpath(link_path)).resolve() == target.resolve()
    except Exception:
        return link_path.exists()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", required=True, help="Real path under ~/.claude (e.g. ~/.claude/skills)")
    ap.add_argument("--cloud-dir", required=True, help="Cloud sync folder (e.g. G:/My Drive/claude-sync)")
    ap.add_argument("--stamp", default="backup", help="Suffix for the .bak backup")
    args = ap.parse_args()

    source = Path(os.path.expanduser(args.source)).resolve()
    cloud = Path(os.path.expanduser(args.cloud_dir))
    cloud.mkdir(parents=True, exist_ok=True)
    target = cloud / source.name

    if source.is_symlink():
        print(f"[skip] {source} is already a link -> {os.path.realpath(source)}")
        return
    if not source.exists():
        print(f"[!] Source does not exist: {source}")
        sys.exit(1)

    # Step 1: ensure a cloud copy exists.
    if target.exists():
        print(f"[adopt] Cloud copy already exists: {target}")
    else:
        print(f"[copy]  {source} -> {target}")
        if source.is_dir():
            shutil.copytree(source, target)
        else:
            shutil.copy2(source, target)

    # Step 2: back up the original, then remove it so we can put a link in its place.
    backup = source.with_name(source.name + f".bak-{args.stamp}")
    if backup.exists():
        print(f"[!] Backup already exists: {backup}  (remove it or use a new --stamp). Aborting.")
        sys.exit(1)
    os.rename(source, backup)
    print(f"[back]  original -> {backup}")

    # Step 3 + 4: create link and verify; restore on failure.
    try:
        method = make_link(target, source)
        if not verify_link(source, target):
            raise RuntimeError("link created but verification failed")
        print(f"[link]  {source}  ({method}) -> {target}")
        print(f"[ok]    verified. Backup kept at {backup} - delete it once you've confirmed Claude works.")
    except Exception as e:
        # Roll back: remove any partial link and restore the original.
        try:
            if source.is_symlink() or source.exists():
                if source.is_dir() and not source.is_symlink():
                    shutil.rmtree(source)
                else:
                    source.unlink()
        except Exception:
            pass
        os.rename(backup, source)
        print(f"[FAIL]  {e}")
        print(f"[undo]  restored original at {source}. Cloud copy left at {target}.")
        sys.exit(1)


if __name__ == "__main__":
    main()
