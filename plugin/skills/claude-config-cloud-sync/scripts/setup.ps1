<#
========================================================================
 클로드 코드 설정 -> 구글 드라이브 클라우드 동기화 : 초보자용 원클릭 셋업
========================================================================
 Python 없이 순수 PowerShell 로만 동작한다 (새 PC 에도 그대로 실행 가능).

 하는 일 (한 번에):
   0) 클로드 설정 폴더(~/.claude) 자동 탐지
   1) 동기화 대상(스킬/커맨드/메모리/CLAUDE.md/settings.json) 나열
   2) 민감정보(토큰/키) 스캔 -> 있으면 경고
   3) 구글 드라이브 데스크톱 앱 탐지 (없으면 winget 자동설치 or 설치안내)
   4) 방식 선택
        - link : 실제 파일을 드라이브에 두고 ~/.claude 에서 정션(junction)으로 연결 -> 자동 동기화
        - zip  : 포터블 항목만 압축 -> 사용자가 웹에 수동 업로드
   5) 안전 실행 (원본 .bak 백업 -> 링크 -> 검증 -> 실패 시 자동 롤백)

 안전 규칙: 인증정보(.credentials.json)와 세션/캐시/로그는 절대 올리지 않는다.

 사용법:
   powershell -ExecutionPolicy Bypass -File setup.ps1
   (옵션)  -Mode auto|zip|link   -CloudDir "G:\내 드라이브"   -Yes(질문없이 기본값)
#>
[CmdletBinding()]
param(
    [string]$ClaudeDir = $env:CLAUDE_CONFIG_DIR,
    [string]$CloudDir  = "",
    [ValidateSet('auto','zip','link')][string]$Mode = 'auto',
    [switch]$Yes
)

$ErrorActionPreference = 'Stop'

# 한글이 콘솔에서 깨지지 않도록 UTF-8 출력 설정 (실패해도 무시)
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

# ---------------------------------------------------------------- 설정값
$SecretNames = @('.credentials.json')
$ExcludeDirs = @('sessions','todos','shell-snapshots','statsig','logs','ide','.credentials','cache')
$ExcludeGlobs = @('*.log','history*','*cache*','.DS_Store')
$TextExts = @('.json','.md','.txt','.yaml','.yml','.env')

$SecretPatterns = @(
    @{ re = 'sk-ant-[A-Za-z0-9_\-]{20,}';                                       label = 'Anthropic key' },
    @{ re = 'sk-[A-Za-z0-9]{20,}';                                              label = 'OpenAI-style key' },
    @{ re = 'ghp_[A-Za-z0-9]{20,}';                                             label = 'GitHub token' },
    @{ re = '(?i)"?access[_-]?token"?\s*[:=]\s*"[^"]{12,}"';                     label = 'access_token' },
    @{ re = '(?i)"?refresh[_-]?token"?\s*[:=]\s*"[^"]{12,}"';                    label = 'refresh_token' },
    @{ re = '(?i)"?api[_-]?key"?\s*[:=]\s*"[^"]{12,}"';                          label = 'api_key' },
    @{ re = '(?i)"?client[_-]?secret"?\s*[:=]\s*"[^"]{12,}"';                    label = 'client_secret' },
    @{ re = 'eyJ[A-Za-z0-9_\-]{20,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}'; label = 'JWT' }
)

$RestoreText = @'
CLAUDE CONFIG BACKUP - 복원 안내
================================

담긴 것: 포터블 클로드 설정만 (skills, commands, memory, CLAUDE.md, settings.json).
인증정보(.credentials.json)와 세션/캐시/로그는 일부러 제외했습니다.

새 PC에서 복원:
1. 압축 풀기.
2. 각 항목을 ~/.claude/ (Windows: C:\Users\<사용자>\.claude\) 에 같은 구조로 복사.
3. memory 경로의 프로젝트 폴더명(예: C--Users-a)은 새 PC 사용자명에 맞게 바꾸세요.
4. 클로드 코드 실행 -> 로그인(인증정보는 없으니 재로그인).
5. 플러그인 마켓플레이스는 필요하면 다시 추가.
'@

# ---------------------------------------------------------------- 출력 헬퍼
function Say([string]$m, [string]$color = 'Gray') { Write-Host $m -ForegroundColor $color }
function Section([string]$t) { Write-Host ""; Write-Host "== $t ==" -ForegroundColor Cyan }
function Ask([string]$q, [string]$default) {
    if ($Yes) { return $default }
    $a = Read-Host "$q [$default]"
    if ([string]::IsNullOrWhiteSpace($a)) { return $default }
    return $a
}

# ---------------------------------------------------------------- 폴더/항목
# 8.3 단축경로(LEEMAN~1)를 실제 긴 이름(LEEMANSEONG)으로 펼친다.
# Get-ChildItem 의 .FullName 은 항상 긴 이름을 돌려주므로, Substring 상대경로
# 계산이 어긋나지 않도록 기준 경로도 같은 형태로 맞춘다.
function Expand-LongPath([string]$p) {
    if ($p -and (Test-Path $p)) { return (Get-Item -LiteralPath $p -Force).FullName }
    return $p
}

function Resolve-ClaudeDir {
    if ($ClaudeDir -and (Test-Path $ClaudeDir)) { return (Expand-LongPath $ClaudeDir) }
    return (Expand-LongPath (Join-Path $env:USERPROFILE '.claude'))
}

function Get-PortableItems([string]$root) {
    # Rel = ~/.claude 기준 상대경로. 클라우드에도 같은 상대경로로 저장해서
    # 여러 프로젝트의 memory/ 가 한 이름으로 충돌하지 않게 한다.
    $items = @()
    foreach ($n in 'skills', 'commands') {
        $p = Join-Path $root $n
        if (Test-Path $p -PathType Container) { $items += [pscustomobject]@{ Label = $n; Path = $p; IsDir = $true; Rel = $n } }
    }
    $proj = Join-Path $root 'projects'
    if (Test-Path $proj -PathType Container) {
        foreach ($d in (Get-ChildItem $proj -Directory | Sort-Object Name)) {
            $mem = Join-Path $d.FullName 'memory'
            if (Test-Path $mem -PathType Container) {
                $rel = Join-Path (Join-Path 'projects' $d.Name) 'memory'
                $items += [pscustomobject]@{ Label = "memory ($($d.Name))"; Path = $mem; IsDir = $true; Rel = $rel }
            }
        }
    }
    foreach ($n in 'CLAUDE.md', 'settings.json') {
        $p = Join-Path $root $n
        if (Test-Path $p -PathType Leaf) { $items += [pscustomobject]@{ Label = $n; Path = $p; IsDir = $false; Rel = $n } }
    }
    return $items
}

# 클라우드(claude-sync)에 이미 올라와 있는 복원 대상들을 나열한다.
# 새 PC에서 로컬에 아직 없는 항목도 이걸로 끌어와 링크한다.
function Get-CloudItems([string]$syncDir) {
    $list = @()
    if (-not (Test-Path $syncDir)) { return $list }
    foreach ($n in 'skills', 'commands') {
        if (Test-Path (Join-Path $syncDir $n) -PathType Container) { $list += [pscustomobject]@{ Label = $n; IsDir = $true; Rel = $n } }
    }
    foreach ($n in 'CLAUDE.md', 'settings.json') {
        if (Test-Path (Join-Path $syncDir $n) -PathType Leaf) { $list += [pscustomobject]@{ Label = $n; IsDir = $false; Rel = $n } }
    }
    $cproj = Join-Path $syncDir 'projects'
    if (Test-Path $cproj -PathType Container) {
        foreach ($d in (Get-ChildItem $cproj -Directory | Sort-Object Name)) {
            $mem = Join-Path $d.FullName 'memory'
            if (Test-Path $mem -PathType Container) {
                $rel = Join-Path (Join-Path 'projects' $d.Name) 'memory'
                $list += [pscustomobject]@{ Label = "memory ($($d.Name))"; IsDir = $true; Rel = $rel }
            }
        }
    }
    return $list
}

function Test-Excluded([string]$path, [string]$root) {
    $name = Split-Path $path -Leaf
    if ($SecretNames -contains $name) { return $true }
    $rel = $path.Substring($root.Length).Trim('\', '/')
    foreach ($p in ($rel -split '[\\/]')) { if ($ExcludeDirs -contains $p) { return $true } }
    foreach ($g in $ExcludeGlobs) { if ($name -like $g) { return $true } }
    return $false
}

# ---------------------------------------------------------------- 시크릿 스캔
function Invoke-SecretScan([string]$root, $items) {
    $anyHit = $false
    foreach ($it in $items) {
        $files = @()
        if ($it.IsDir) {
            $files = Get-ChildItem $it.Path -Recurse -File -ErrorAction SilentlyContinue |
                     Where-Object { $TextExts -contains $_.Extension.ToLower() }
        } else {
            $files = @(Get-Item $it.Path)
        }
        foreach ($f in $files) {
            $text = ''
            try { $text = Get-Content $f.FullName -Raw -ErrorAction Stop } catch { continue }
            foreach ($pat in $SecretPatterns) {
                $m = [regex]::Matches($text, $pat.re)
                if ($m.Count -gt 0) {
                    $anyHit = $true
                    $snip = $m[0].Value
                    if ($snip.Length -gt 60) { $snip = $snip.Substring(0, 57) + '...' }
                    Say ("  [!] {0}" -f $f.FullName) Yellow
                    Say ("        {0}: {1}" -f $pat.label, $snip) DarkYellow
                }
            }
        }
    }
    return $anyHit
}

# ---------------------------------------------------------------- 구글 드라이브
function Test-DriveInstalled {
    if (Get-Process GoogleDriveFS -ErrorAction SilentlyContinue) { return $true }
    foreach ($p in @("$env:ProgramFiles\Google\Drive File Stream", "${env:ProgramFiles(x86)}\Google\Drive File Stream")) {
        if (Test-Path $p) { return $true }
    }
    return $false
}

function Find-GoogleDrive {
    # 1) 미러 모드 / 구버전: 사용자 폴더 아래
    foreach ($c in @(
        (Join-Path $env:USERPROFILE 'My Drive'),
        (Join-Path $env:USERPROFILE 'Google Drive'),
        (Join-Path $env:USERPROFILE '내 드라이브'))) {
        if (Test-Path $c) { return $c }
    }
    # 2) 스트리밍 모드: 가상 드라이브 문자 아래 "My Drive" / "내 드라이브"
    foreach ($d in (Get-PSDrive -PSProvider FileSystem)) {
        foreach ($sub in @('My Drive', '내 드라이브')) {
            $c = Join-Path $d.Root $sub
            if (Test-Path $c) { return $c }
        }
    }
    return $null
}

function Install-GoogleDrive {
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $winget) {
        Say "winget이 없어 자동 설치를 못 합니다. 아래에서 직접 설치하세요:" Yellow
        Say "  https://www.google.com/drive/download/" Yellow
        return $false
    }
    Say "winget으로 Google Drive를 설치합니다... (창이 뜨면 진행하세요)" Cyan
    try {
        winget install --id Google.GoogleDrive -e --accept-source-agreements --accept-package-agreements
        return $true
    } catch {
        Say "winget 설치 실패: $($_.Exception.Message)" Red
        Say "직접 설치: https://www.google.com/drive/download/" Yellow
        return $false
    }
}

# ---------------------------------------------------------------- 링크 유틸
function Test-IsLink([string]$p) {
    if (-not (Test-Path $p)) { return $false }
    $a = (Get-Item $p -Force).Attributes
    return (($a -band [IO.FileAttributes]::ReparsePoint) -eq [IO.FileAttributes]::ReparsePoint)
}

function Invoke-Mklink([string]$flag, [string]$link, [string]$target) {
    if ([string]::IsNullOrEmpty($flag)) { $cmd = "mklink `"$link`" `"$target`"" }
    else { $cmd = "mklink $flag `"$link`" `"$target`"" }
    $out = cmd /c $cmd 2>&1
    if ($LASTEXITCODE -ne 0) { throw "mklink 실패: $out" }
}

function Remove-LinkOnly([string]$path, [bool]$isDir) {
    # 정션/심링크만 제거 (대상 원본 파일은 건드리지 않음)
    if ($isDir) { cmd /c "rmdir `"$path`"" | Out-Null }
    else { Remove-Item $path -Force }
}

# 한 항목을 클라우드와 링크로 연결한다. 방향 자동 판별:
#   - push : 로컬에 원본이 있고 클라우드엔 없음 -> 클라우드로 올린 뒤 링크
#   - pull : 클라우드에 있고 로컬엔 없음(새 PC) -> 부모폴더 만들고 링크만
#   - both : 둘 다 있으면 클라우드를 정본으로 삼아 원본을 .bak 백업 후 링크
# 원본은 "작동하는 링크"가 검증되기 전까지 절대 옮기지 않는다.
function Connect-Item([string]$root, [string]$syncDir, $item, [string]$stamp) {
    $source = Join-Path $root $item.Rel
    $target = Join-Path $syncDir $item.Rel
    $name = $item.Rel

    if (Test-IsLink $source) { Say "  [skip] 이미 링크됨: $name" DarkGray; return $true }

    $sourceExists = Test-Path $source
    $targetExists = Test-Path $target

    # 1) 클라우드 사본 확보
    if ($targetExists) {
        Say "  [adopt] 클라우드 정본 사용: $name" DarkGray
    } elseif ($sourceExists) {
        Say "  [push]  $name -> 드라이브"
        try {
            New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
            if ($item.IsDir) { Copy-Item $source $target -Recurse -Force }
            else { Copy-Item $source $target -Force }
        } catch {
            Say "  [FAIL]  $name : 클라우드로 복사 실패 - $($_.Exception.Message)" Red
            return $false
        }
    } else {
        Say "  [FAIL]  $name : 로컬에도 클라우드에도 없음" Red
        return $false
    }

    # 새 PC(pull): 링크가 들어갈 부모 폴더가 없으면 만든다 (예: projects/<id>/).
    $sparent = Split-Path $source
    if (-not (Test-Path $sparent)) { New-Item -ItemType Directory -Path $sparent -Force | Out-Null }

    # 2) 링크를 임시 이름으로 먼저 만들어 검증한다.
    $tmp = "$source.newlink"
    if (Test-Path $tmp) { try { Remove-LinkOnly $tmp $item.IsDir } catch { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
    try {
        if ($item.IsDir) {
            Invoke-Mklink '/J' $tmp $target        # 정션: 관리자 불필요
        } else {
            try { Invoke-Mklink '' $tmp $target }   # 심링크: 관리자/개발자모드 필요
            catch { Invoke-Mklink '/H' $tmp $target } # 하드링크 폴백(같은 볼륨일 때)
        }
        if (-not (Test-Path $tmp)) { throw '링크가 생성되지 않음' }
    } catch {
        if (Test-Path $tmp) { try { Remove-LinkOnly $tmp $item.IsDir } catch { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
        # 단일 파일은 다른 볼륨(G:)이면 링크가 원래 안 된다.
        # 새 PC에서 원본이 없으면 최소한 복사라도 해서 환경을 재현한다(자동동기화는 안 됨).
        if (-not $item.IsDir -and -not $sourceExists) {
            try {
                Copy-Item $target $source -Force
                Say "  [copy]  $name : 링크 불가 -> 1회 복사함(자동동기화 아님, 개발자 모드 시 링크 가능)" Yellow
                return $true
            } catch {}
        }
        Say "  [FAIL]  $name : $($_.Exception.Message)" Red
        if ($sourceExists) { Say "          원본은 그대로 있습니다. 클라우드 사본은 $target 에 남김." Yellow }
        return $false
    }

    # 3) 검증된 링크 준비됨 -> (원본이 있으면) .bak 로 백업, 링크를 제자리로 스왑.
    if ($sourceExists) {
        $bak = "$source.bak-$stamp"
        if (Test-Path $bak) {
            if (Test-Path $tmp) { try { Remove-LinkOnly $tmp $item.IsDir } catch {} }
            Say "  [!] 백업이 이미 있음: $bak (건너뜀)" Yellow; return $false
        }
        Rename-Item $source $bak
    }
    Rename-Item $tmp $source
    Say "  [ok]    $name  연결 완료" Green
    return $true
}

# ---------------------------------------------------------------- 백업 zip
function Copy-PortableTree([string]$src, [string]$dest, [string]$root) {
    $src = Expand-LongPath $src
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    foreach ($f in (Get-ChildItem $src -Recurse -File -ErrorAction SilentlyContinue)) {
        if (Test-Excluded $f.FullName $root) { continue }
        $rel = $f.FullName.Substring($src.Length).Trim('\', '/')
        $d = Join-Path $dest $rel
        New-Item -ItemType Directory -Path (Split-Path $d) -Force | Out-Null
        Copy-Item $f.FullName $d -Force
    }
}

function New-BackupZip([string]$root, $items, [string]$outPath) {
    $stage = Join-Path $env:TEMP ("claude-backup-" + (Get-Date -Format 'yyyyMMddHHmmss'))
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    $stage = Expand-LongPath $stage
    $root = Expand-LongPath $root
    foreach ($it in $items) {
        $rel = $it.Path.Substring($root.Length).Trim('\', '/')
        $dest = Join-Path $stage $rel
        if ($it.IsDir) {
            Copy-PortableTree $it.Path $dest $root
        } elseif (-not (Test-Excluded $it.Path $root)) {
            New-Item -ItemType Directory -Path (Split-Path $dest) -Force | Out-Null
            Copy-Item $it.Path $dest -Force
        }
    }
    Set-Content -Path (Join-Path $stage 'RESTORE-README.txt') -Value $RestoreText -Encoding UTF8
    if (Test-Path $outPath) { Remove-Item $outPath -Force }
    New-Item -ItemType Directory -Path (Split-Path $outPath) -Force | Out-Null
    # Compress-Archive -Path "<dir>\*" 는 엔트리 경로를 망가뜨리는 알려진 버그가 있어
    # CreateFromDirectory 로 스테이징 루트 기준의 깔끔한 상대경로를 만든다.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $outPath)
    Remove-Item $stage -Recurse -Force
    return (Get-Item $outPath)
}

# ================================================================ 메인
Write-Host ""
Write-Host "  클로드 설정 -> 구글 드라이브 동기화 셋업 (초보자용)" -ForegroundColor White
Write-Host "  ------------------------------------------------" -ForegroundColor DarkGray

Section "0. 클로드 설정 폴더 확인"
$root = Resolve-ClaudeDir
if (-not (Test-Path $root)) { Say "클로드 설정 폴더를 못 찾음: $root" Red; exit 1 }
Say "설정 폴더: $root" Green
$items = @(Get-PortableItems $root)
if ($items.Count -eq 0) { Say "동기화할 포터블 항목이 없습니다 (skills/commands/memory/CLAUDE.md/settings.json)." Yellow; exit 1 }
Say "동기화 대상:"
foreach ($it in $items) {
    $kind = if ($it.IsDir) { 'dir ' } else { 'file' }
    Say ("  - {0,-22} {1}" -f $it.Label, $kind)
}

Section "1. 민감정보 스캔"
$hit = Invoke-SecretScan $root $items
if ($hit) {
    Say ""
    Say "  ^ 위 파일에 토큰/키로 보이는 값이 있습니다. 올리기 전에 확인/삭제하세요." Yellow
    $go = Ask "그래도 계속할까요? (y/n)" 'n'
    if ($go -notmatch '^(y|yes)$') { Say "중단했습니다. 민감정보를 정리한 뒤 다시 실행하세요." Yellow; exit 0 }
} else {
    Say "  OK - 포터블 항목에서 시크릿으로 보이는 문자열은 없습니다." Green
}
Say "  (항상 제외: .credentials.json, sessions/, cache/, logs/ 등)" DarkGray

Section "2. 방식 결정"
$chosen = $Mode
$drive = $null

if ($chosen -eq 'zip') {
    Say "백업 zip 방식으로 진행합니다."
} else {
    # link 또는 auto -> 구글 드라이브 확보 시도
    if ($CloudDir -and (Test-Path $CloudDir)) {
        $drive = (Resolve-Path $CloudDir).Path
        Say "지정한 클라우드 폴더 사용: $drive" Green
    } else {
        $installed = Test-DriveInstalled
        $drive = Find-GoogleDrive
        if (-not $drive) {
            if (-not $installed) {
                Say "구글 드라이브 데스크톱 앱이 설치되어 있지 않습니다." Yellow
                $ans = Ask "지금 자동 설치할까요? (y=설치 / n=백업 zip으로 진행)" 'y'
                if ($ans -match '^(y|yes)$') {
                    if (Install-GoogleDrive) {
                        Say ""
                        Say ">> 구글 드라이브 앱에서 로그인/동기화를 완료한 뒤 아래에서 Enter를 누르세요." Cyan
                        if (-not $Yes) { [void](Read-Host "준비되면 Enter") }
                        $drive = Find-GoogleDrive
                    }
                }
            } else {
                Say "드라이브 앱은 있으나 동기화 폴더를 못 찾았습니다 (로그인 전일 수 있음)." Yellow
                Say ">> 로그인/동기화 완료 후 Enter를 누르세요." Cyan
                if (-not $Yes) { [void](Read-Host "준비되면 Enter") }
                $drive = Find-GoogleDrive
            }
        }
        # 그래도 못 찾으면 직접 입력 받기
        if (-not $drive -and -not $Yes) {
            $manual = Read-Host "드라이브 로컬 폴더 경로를 직접 입력 (건너뛰려면 그냥 Enter)"
            if ($manual -and (Test-Path $manual)) { $drive = (Resolve-Path $manual).Path }
        }
    }

    if ($drive) {
        Say "클라우드 폴더 확인: $drive" Green
        if ($chosen -eq 'auto') {
            $m = Ask "자동 동기화(link) / 백업 zip 중 어느 쪽? (link/zip)" 'link'
            $chosen = if ($m -match '^z') { 'zip' } else { 'link' }
        }
    } else {
        Say "구글 드라이브를 확보하지 못해 백업 zip 방식으로 진행합니다." Yellow
        $chosen = 'zip'
    }
}

Section "3. 실행"
if ($chosen -eq 'link') {
    $syncDir = Join-Path $drive 'claude-sync'
    New-Item -ItemType Directory -Path $syncDir -Force | Out-Null
    Say "동기화 폴더: $syncDir"

    # 로컬 항목 + 클라우드에만 있는 항목(새 PC 복원용)을 Rel 기준으로 합친다.
    $byRel = [ordered]@{}
    foreach ($it in $items) { $byRel[$it.Rel] = $it }
    foreach ($ci in (Get-CloudItems $syncDir)) { if (-not $byRel.Contains($ci.Rel)) { $byRel[$ci.Rel] = $ci } }
    Say "처리 대상: $($byRel.Count)개 (로컬 $($items.Count) + 클라우드 추가 $($byRel.Count - $items.Count))" DarkGray

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $ok = 0; $fail = 0
    foreach ($it in $byRel.Values) {
        if (Connect-Item $root $syncDir $it $stamp) { $ok++ } else { $fail++ }
    }
    Say ""
    Say "완료: 성공 $ok / 실패 $fail" Green
    Say "기존 원본은 <이름>.bak-$stamp 로 백업됨. 클로드가 정상 동작하면 지워도 됩니다." DarkGray
    Say "다른 PC: 구글 드라이브 동기화 후, 그 PC에서 이 스크립트를 -Mode link 로 실행하면" DarkGray
    Say "         로컬에 없는 skills/commands 등도 클라우드에서 자동으로 끌어와 연결합니다." DarkGray
    Say "참고: memory 는 프로젝트 경로별로 폴더가 갈립니다. 다른 PC에서 같은 프로젝트 경로를" DarkGray
    Say "      쓸 때만 그 memory 가 이어집니다(경로가 다르면 새 memory 가 생깁니다)." DarkGray
    if ($fail -gt 0) {
        Say ""
        Say "실패 항목이 있으면 개발자 모드를 켜거나 zip 백업을 함께 쓰세요:" Yellow
        Say "  powershell -ExecutionPolicy Bypass -File setup.ps1 -Mode zip" Yellow
    }
} else {
    $out = Ask "백업 zip 저장 경로" (Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\claude-backup.zip')
    $zip = New-BackupZip $root $items $out
    Say ""
    Say "생성됨: $($zip.FullName)  ($([math]::Round($zip.Length/1KB,1)) KB)" Green
    Say "이 zip을 구글 드라이브 웹(drive.google.com)에 드래그해서 올리세요." Cyan
    Say "제외됨: .credentials.json, sessions/, cache/, logs/ (클라우드에 올리지 않음)." DarkGray
}

Write-Host ""
Say "끝났습니다." White
