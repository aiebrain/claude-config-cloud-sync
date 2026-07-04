#!/usr/bin/env bash
# =====================================================================
# 클로드 설정 -> 구글 드라이브 동기화 : 초보자용 원클릭 셋업 (macOS/Linux)
# 순수 python 스크립트(inventory_and_scan / make_backup_zip / link_item)를
# 순서대로 호출한다. python3 필요.
#
# 사용법:
#   bash setup.sh              # 자동 (드라이브 탐지 -> 링크 or zip)
#   bash setup.sh --zip        # 백업 zip 만 강제
#   bash setup.sh --cloud "/path/to/Google Drive"
# =====================================================================
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PY="$(command -v python3 || command -v python || true)"
if [ -z "$PY" ]; then
  echo "[!] python3 가 필요합니다. 먼저 파이썬을 설치하세요."
  exit 1
fi

MODE="auto"
CLOUD=""
while [ $# -gt 0 ]; do
  case "$1" in
    --zip) MODE="zip"; shift;;
    --link) MODE="link"; shift;;
    --cloud) CLOUD="$2"; shift 2;;
    *) echo "알 수 없는 옵션: $1"; exit 1;;
  esac
done

echo "== 0/1. 대상 조사 + 민감정보 스캔 =="
"$PY" "$HERE/inventory_and_scan.py"

# 구글 드라이브 로컬 폴더 탐지 (macOS / Linux 흔한 위치)
find_drive() {
  if [ -n "$CLOUD" ] && [ -d "$CLOUD" ]; then echo "$CLOUD"; return; fi
  for c in \
    "$HOME/Library/CloudStorage/"GoogleDrive-*/My\ Drive \
    "$HOME/Google Drive" \
    "$HOME/GoogleDrive"; do
    if [ -d "$c" ]; then echo "$c"; return; fi
  done
  echo ""
}

DRIVE="$(find_drive || true)"

if [ "$MODE" = "zip" ]; then
  DRIVE=""
fi

echo ""
if [ "$MODE" != "zip" ] && [ -n "$DRIVE" ]; then
  echo "== 2/3. 자동 동기화(심링크) : $DRIVE/claude-sync =="
  CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  STAMP="$(date +%Y%m%d-%H%M%S)"
  # 포터블 디렉터리 항목만 링크 (단일 파일은 zip 권장)
  for name in skills commands; do
    [ -d "$CLAUDE_DIR/$name" ] && \
      "$PY" "$HERE/link_item.py" --source "$CLAUDE_DIR/$name" --cloud-dir "$DRIVE/claude-sync" --stamp "$STAMP" || true
  done
  for mem in "$CLAUDE_DIR"/projects/*/memory; do
    [ -d "$mem" ] && \
      "$PY" "$HERE/link_item.py" --source "$mem" --cloud-dir "$DRIVE/claude-sync" --stamp "$STAMP" || true
  done
  echo ""
  echo "완료. CLAUDE.md / settings.json 은 아래 zip 백업으로 함께 보관하세요:"
  "$PY" "$HERE/make_backup_zip.py"
else
  echo "== 2. 백업 zip 만들기 =="
  if [ -z "$DRIVE" ] && [ "$MODE" != "zip" ]; then
    echo "  (구글 드라이브 로컬 폴더를 못 찾아 zip 방식으로 진행합니다.)"
  fi
  "$PY" "$HERE/make_backup_zip.py"
  echo ""
  echo "생성된 zip 을 구글 드라이브 웹(drive.google.com)에 올리세요."
fi

echo ""
echo "끝났습니다."
