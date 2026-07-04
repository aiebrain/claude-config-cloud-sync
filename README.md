# claude-config-cloud-sync

**Claude Code 설정(스킬·커맨드·메모리·`CLAUDE.md`·`settings.json`)을 구글 드라이브로 백업하거나, 여러 PC에서 자동 동기화하는 스킬.**

- 📖 **가이드 문서**: https://claude-config-cloud-sync.vercel.app
- ⬇ **스킬 다운로드**: [`claude-config-cloud-sync.skill`](./claude-config-cloud-sync.skill)
- 🖥 지원: Windows · macOS · Linux · Claude Code

인증 토큰(`.credentials.json`) 등 민감 파일은 **절대 올리지 않고**, 세션·캐시·로그처럼 계속 변하는 파일은 제외합니다.

---

## 무엇을 하나요

| 방식 | 설명 | 클라우드 앱 | 자동 반영 |
|------|------|:-----------:|:---------:|
| **A · 백업 zip** | 포터블 항목만 압축 → 웹에 수동 업로드 | 불필요 | ✗ |
| **B · 자동 동기화(링크)** | 실제 파일을 드라이브에 두고 `~/.claude`에서 정션으로 연결 | 필요 | ✓ 모든 PC |

클라우드 앱이 없으면 자동으로 방식 A로, 있으면 방식 B를 권합니다. 스크립트가 상황을 감지해 안내합니다.

## 설치 (Windows)

**PowerShell 원클릭:**

```powershell
$dest = "$env:USERPROFILE\.claude\skills"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$zip  = "$env:TEMP\claude-config-cloud-sync.zip"
Invoke-WebRequest "https://claude-config-cloud-sync.vercel.app/claude-config-cloud-sync.skill" -OutFile $zip
Expand-Archive $zip -DestinationPath $dest -Force
```

**또는 git clone:**

```bash
git clone https://github.com/aiebrain/claude-config-cloud-sync
cp -r claude-config-cloud-sync/skill "$HOME/.claude/skills/claude-config-cloud-sync"
```

Claude Code를 다시 시작하고 `/` 를 입력했을 때 `claude-config-cloud-sync` 가 보이면 설치 완료입니다.

## 사용

- **슬래시 커맨드**: `/claude-config-cloud-sync`
- **자연어**: “설정 백업해줘”, “다른 PC에서도 스킬 쓰고 싶어”, “구글 드라이브로 동기화”, “새 컴퓨터에서 복원”
- **초보자**: 설치된 스킬 폴더의 `setup.bat` 을 더블클릭 (파이썬 불필요)

## 진행 순서

0. **대상 조사 + 민감정보 스캔** — 읽기 전용, 토큰/키 패턴 검사
1. **구글 드라이브 탐지** — 없으면 `winget` 설치 안내 → 재탐지 → 안 되면 zip으로 폴백
2. **실행** — zip 압축 또는 안전한 링크 스왑(검증된 링크만 원본과 교체)
3. **다른 PC 재현** — `-Mode link` 실행 시 로컬에 없는 항목도 클라우드에서 자동 pull

## 저장소 구조

```
skill/                              # 스킬 소스 (~/.claude/skills/ 에 설치)
  SKILL.md
  setup.bat                         # Windows 더블클릭 런처
  scripts/
    setup.ps1                       # Windows 원클릭 셋업 (순수 PowerShell)
    setup.sh                        # macOS/Linux 셋업
    inventory_and_scan.py           # 대상 조사 + 시크릿 스캔
    make_backup_zip.py              # 백업 zip
    link_item.py                    # 안전 링크 연결
    common.py
  references/cloud-folders.md
claude-config-cloud-sync.skill      # 패키지 (다운로드용)
index.html                          # 가이드 사이트 (Vercel)
```

## 안전 규칙

- **절대 제외**: `.credentials.json`, 토큰/키가 든 파일
- **동기화 제외(휘발성)**: `sessions/` · `cache/` · `logs/` · `shell-snapshots/` · `history*` · `statsig/`
- 파괴적 단계 전 백업, 링크는 검증 성공 후에만 원본과 교체

> **memory 주의**: `projects/<id>/memory` 의 `<id>` 는 작업 폴더 경로에서 생성됩니다. 두 PC가 완전히 같은 경로로 그 프로젝트를 열 때만 memory 가 이어집니다. skills·commands·CLAUDE.md·settings.json 은 경로와 무관하게 재현됩니다.

## 라이선스

MIT
