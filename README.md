# claude-config-cloud-sync

**Claude Code 설정(스킬·커맨드·메모리·`CLAUDE.md`·`settings.json`)을 구글 드라이브로 백업하거나, 여러 PC에서 자동 동기화하는 스킬.**

- 📖 **가이드(초보자용)**: https://claude-config-cloud-sync.vercel.app
- ⬇ **스킬 다운로드**: [`claude-config-cloud-sync.skill`](./claude-config-cloud-sync.skill)
- 🖥 Windows · macOS · Linux · Claude Code

인증 토큰(`.credentials.json`) 등 민감 파일은 **절대 올리지 않고**, 세션·캐시·로그처럼 계속 변하는 파일은 제외합니다.

---

## 설치 — 클로드 코드에 GitHub 링크로 (가장 쉬움)

**방법 1 · 붙여넣고 물어보기** — 클로드 코드 대화창에 그대로 붙여넣기:

```
https://github.com/aiebrain/claude-config-cloud-sync
이 깃허브 스킬을 내 클로드 코드에 설치하고, 설정을 구글 드라이브에 백업해줘
```

**방법 2 · 플러그인 마켓플레이스** — 클로드 코드에서:

```
/plugin marketplace add aiebrain/claude-config-cloud-sync
/plugin install claude-config-cloud-sync@aiebrain-skills
```

설치 후 `/` 를 입력했을 때 `claude-config-cloud-sync` 가 보이면 완료입니다.

<details>
<summary>고급 설치 (다운로드 / PowerShell / git clone)</summary>

**PowerShell 원클릭:**

```powershell
$dest = "$env:USERPROFILE\.claude\skills"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$zip  = "$env:TEMP\ccs.zip"
Invoke-WebRequest "https://claude-config-cloud-sync.vercel.app/claude-config-cloud-sync.skill" -OutFile $zip
Expand-Archive $zip -DestinationPath $dest -Force
```

**git clone:**

```bash
git clone https://github.com/aiebrain/claude-config-cloud-sync
cp -r claude-config-cloud-sync/plugin/skills/claude-config-cloud-sync "$HOME/.claude/skills/claude-config-cloud-sync"
```
</details>

## 사용

- **말로 시키기**: “설정 백업해줘”, “다른 PC에서도 스킬 쓰고 싶어”, “구글 드라이브로 동기화”, “새 컴퓨터에서 복원”
- **슬래시 커맨드**: `/claude-config-cloud-sync`
- **컴퓨터에 익숙하면**: 설치된 스킬 폴더의 `setup.bat` 더블클릭 (파이썬 불필요)

## 진행 순서

1. **대상 확인 + 민감정보 스캔** — 읽기 전용, 토큰/키 패턴 검사
2. **구글 드라이브 탐지** — 없으면 `winget` 설치 안내 → 재탐지 → 안 되면 zip으로 폴백
3. **실행** — zip 백업 또는 안전한 링크 연결(검증된 링크만 원본과 교체)
4. **다른 PC 재현** — 다시 실행 시 로컬에 없는 항목도 클라우드에서 자동 pull

## 저장소 구조

```
.claude-plugin/marketplace.json          # 플러그인 마켓플레이스 catalog
plugin/
  .claude-plugin/plugin.json             # 플러그인 매니페스트
  skills/claude-config-cloud-sync/       # 스킬 본체
    SKILL.md
    setup.bat                            # Windows 더블클릭 런처
    scripts/setup.ps1                    # Windows 원클릭 셋업 (순수 PowerShell)
    scripts/setup.sh                     # macOS/Linux 셋업
    scripts/{inventory_and_scan,make_backup_zip,link_item,common}.py
    references/cloud-folders.md
claude-config-cloud-sync.skill           # 스킬 단독 패키지 (다운로드용)
index.html                               # 가이드 사이트 (Vercel)
```

## 안전 규칙

- **절대 제외**: `.credentials.json`, 토큰/키가 든 파일
- **동기화 제외(휘발성)**: `sessions/` · `cache/` · `logs/` · `shell-snapshots/` · `history*` · `statsig/`
- 파괴적 단계 전 백업, 링크는 검증 성공 후에만 원본과 교체

> **memory 주의**: `projects/<id>/memory` 의 `<id>` 는 작업 폴더 경로에서 생성됩니다. 두 PC가 완전히 같은 경로로 그 프로젝트를 열 때만 memory 가 이어집니다. skills·commands·CLAUDE.md·settings.json 은 경로와 무관하게 재현됩니다.

## 라이선스

MIT
