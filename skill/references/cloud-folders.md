# 클라우드 폴더 탐지 · 앱 설치 · 정션 주의점

## 클라우드 데스크톱 폴더 탐지

방식 B는 로컬에 동기화되는 클라우드 폴더가 있어야 한다. OS별 흔한 위치:

### 구글 드라이브 (Google Drive for desktop)
- **Windows**: 보통 가상 드라이브 `G:\내 드라이브\` (또는 `G:\My Drive\`). 미러 모드면
  `C:\Users\<사용자>\My Drive\`일 수도 있음. 설치 확인: `GoogleDriveFS.exe` 프로세스,
  또는 `C:\Program Files\Google\Drive File Stream\`.
- **macOS**: `~/Library/CloudStorage/GoogleDrive-<계정>/My Drive/` 또는 `~/Google Drive/`.

### OneDrive
- **Windows**: `C:\Users\<사용자>\OneDrive\` (환경변수 `%OneDrive%`). 개인/회사 계정별로 여러 개일 수 있음.
- **macOS**: `~/Library/CloudStorage/OneDrive-<...>/`.

### Dropbox
- **Windows/macOS**: `~/Dropbox/`. 정확한 경로는 `~/.dropbox/info.json`의 `path` 값.

### 탐지 요령
- Windows: `Get-PSDrive`로 드라이브 목록, `Get-Process GoogleDriveFS -ErrorAction SilentlyContinue`로 앱 실행 여부.
- 폴더가 실제로 존재하고 쓰기 가능한지 확인한 뒤 그 안에 `claude-sync/`를 만든다.
- 못 찾으면 사용자에게 클라우드 로컬 폴더 경로를 직접 물어본다.

## 구글 드라이브 앱 설치 안내 (미설치 시)

방식 B를 원하는데 앱이 없으면 이렇게 안내한다:

1. https://www.google.com/drive/download/ 에서 **Google Drive for desktop** 내려받기
2. 설치 후 구글 계정 로그인
3. 설치되면 새 드라이브(보통 `G:`)나 동기화 폴더가 생김 — 그 경로를 알려주면 이어서 링크를 걸어준다
4. 앱 설치 없이 당장 쓰려면 → 방식 A(백업 zip) 수동 업로드로 먼저 진행

## 정션(junction) 주의점 (Windows)

- **정션은 관리자 권한 없이** 만들 수 있어서 심링크(`mklink /D`, 관리자 필요)보다 이 용도에 편하다.
- 정션은 **로컬 볼륨 대상**에서 가장 안정적. 구글 드라이브 **미러 모드**(로컬에 실제 파일이 있는 폴더,
  보통 `C:` 아래)면 정션이 잘 동작한다.
- 구글 드라이브 **스트리밍 모드**의 가상 드라이브(`G:`)는 파일시스템이 특수해서 정션 대상이 될 때
  드물게 문제가 생길 수 있다. 이럴 땐 미러 모드로 바꾸거나, 링크 방향을 반대로(클라우드 폴더 쪽을 실제로 두고
  `~/.claude`에서 링크) 두는 기본 전략이 오히려 안전하다 — 이 스킬의 `link_item.py`가 그렇게 한다.
- 링크 생성 후 반드시 검증: 링크를 통해 실제 파일이 읽히는지 확인한다.

## 무엇을 제외하는가 (민감/휘발성)

절대 올리지 않음:
- `.credentials.json`, `.credentials/` — 인증 토큰
- 토큰·API 키가 든 파일 일체

동기화에서 제외(계속 변함 / 기기 고유):
- `sessions/`, `todos/`, `history*`, `shell-snapshots/`
- `statsig/`, `*cache*`, `logs/`, `*.log`
- `projects/*/` 하위 중 `memory/`를 **제외한** 나머지(세션 기록 등)
- `ide/`, `.DS_Store` 등 OS 부산물
