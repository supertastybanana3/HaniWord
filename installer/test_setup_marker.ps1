# 2026-12-10: setup_tasks.ps1 の日本語を足した印を書く関数 (Write-JapaneseAddedMarker) の試験。setup_tasks.ps1 は実行しない (関数だけを読み出す)。
# %TEMP% に作ったフォルダで、ふつうに書ける・同じ名前の物があれば書かない・名前が違えば書かない・フォルダが無ければ書かない・
# フォルダがジャンクションなら書かない・印の名前がシンボリックリンクなら書かない (作る権限が無ければ飛ばす) を確かめる。
# 使い方 (管理者でなくてよい): powershell -NoProfile -ExecutionPolicy Bypass -File installer\test_setup_marker.ps1
$ErrorActionPreference = "Stop"
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot "setup_tasks.ps1"), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw "setup_tasks.ps1 does not parse: $errors" }
$function = $ast.Find({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "Write-JapaneseAddedMarker" }, $true)
if (-not $function) { throw "Write-JapaneseAddedMarker is missing in setup_tasks.ps1" }
Invoke-Expression $function.Extent.Text

$root = Join-Path $env:TEMP ("hw_marker_test_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $root | Out-Null
$passed = 0
function Check([bool]$condition, [string]$what) {
    if (-not $condition) { throw "FAIL: $what" }
    $script:passed++
}
try {
    # ふつう: 書ける
    $plain = Join-Path $root "plain"; New-Item -ItemType Directory -Path $plain | Out-Null
    $marker = Join-Path $plain "ja_added.txt"
    Check (Write-JapaneseAddedMarker $marker) "plain folder writes the marker"
    Check ((Get-Content -LiteralPath $marker -Raw) -eq "1") "the marker says 1"
    # 同じ名前の物がもうある: 書かない (中身はそのまま)
    $existing = Join-Path $root "existing"; New-Item -ItemType Directory -Path $existing | Out-Null
    Set-Content -LiteralPath (Join-Path $existing "ja_added.txt") -Value "x" -NoNewline
    Check (-not (Write-JapaneseAddedMarker (Join-Path $existing "ja_added.txt"))) "an existing file is not overwritten"
    Check ((Get-Content -LiteralPath (Join-Path $existing "ja_added.txt") -Raw) -eq "x") "the existing file keeps its contents"
    # 名前が違う・フォルダが無い: 書かない
    Check (-not (Write-JapaneseAddedMarker (Join-Path $plain "other.txt"))) "another name is refused"
    Check (-not (Test-Path -LiteralPath (Join-Path $plain "other.txt"))) "no file with another name"
    Check (-not (Write-JapaneseAddedMarker (Join-Path $root "missing\ja_added.txt"))) "a missing folder is refused"
    # フォルダがジャンクション: 書かない (先のフォルダに何も作らない)
    $target = Join-Path $root "target"; New-Item -ItemType Directory -Path $target | Out-Null
    $junction = Join-Path $root "junction"; New-Item -ItemType Junction -Path $junction -Target $target | Out-Null
    Check (-not (Write-JapaneseAddedMarker (Join-Path $junction "ja_added.txt"))) "a junction folder is refused"
    Check (-not (Test-Path -LiteralPath (Join-Path $target "ja_added.txt"))) "nothing is written through the junction"
    # 印の名前がシンボリックリンク: 書かない (先のファイルはそのまま)。作る権限が無ければ飛ばす
    $victim = Join-Path $root "victim.txt"; Set-Content -LiteralPath $victim -Value "keep" -NoNewline
    $linkFolder = Join-Path $root "link"; New-Item -ItemType Directory -Path $linkFolder | Out-Null
    $link = Join-Path $linkFolder "ja_added.txt"
    $made = $true
    try { New-Item -ItemType SymbolicLink -Path $link -Target $victim -ErrorAction Stop | Out-Null } catch { $made = $false; Write-Output "skip: cannot create a symbolic link here ($($_.Exception.Message))" }
    if ($made) {
        Check (-not (Write-JapaneseAddedMarker $link)) "a symbolic link at the marker is refused"
        Check ((Get-Content -LiteralPath $victim -Raw) -eq "keep") "the link target keeps its contents"
    }
    Write-Output "PASS $passed"
} finally {
    if (Test-Path -LiteralPath $junction) { [IO.Directory]::Delete($junction) }
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
