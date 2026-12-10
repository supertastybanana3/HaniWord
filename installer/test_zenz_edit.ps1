# 2026-12-04: install_user_files.ps1 の変換の AI モデルの写しを作る関数 (Install-ZenzEdit) の試験。
# install_user_files.ps1 は実行しない (%APPDATA% には触らない)。関数だけを読み出し、%TEMP% に作った偽のモデルと表で試す。
# -Model に取得したモデル (zenz-v3.2-small.gguf) を渡すと、リポジトリの zenz_edit.tsv を当てて、表の SHA-256 の写しができるかも試す。
# 使い方 (管理者でなくてよい): powershell -NoProfile -ExecutionPolicy Bypass -File installer\test_zenz_edit.ps1 [-Model <zenz-v3.2-small.gguf>]
param([string]$Model = "")
$ErrorActionPreference = "Stop"
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot "install_user_files.ps1"), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw "install_user_files.ps1 does not parse: $errors" }
foreach ($name in @("Test-Linked", "Get-Sha256Hex", "Install-ZenzEdit")) {
    $function = $ast.Find({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    if (-not $function) { throw "$name is missing in install_user_files.ps1" }
    . ([scriptblock]::Create($function.Extent.Text))
}

$root = Join-Path ([IO.Path]::GetTempPath()) "haniword_zenz_edit_test_$PID"
$payload = Join-Path $root "payload"
$data = Join-Path $root "data"
$failures = @()
function Check([bool]$Condition, [string]$What) { if (-not $Condition) { $script:failures += $What } }
$source = Join-Path $payload "zenz-v3.2-small.gguf"
$result = Join-Path $data "zenz-v3.2-small-hw.gguf"
$table = Join-Path $payload "zenz_edit.tsv"
function Write-Table([string]$SourceSha, [string]$ResultSha, [string[]]$Runs, [string]$ResultName = "zenz-v3.2-small-hw.gguf", [int]$Size = 64) {
    $lines = @("# test", "source`tzenz-v3.2-small.gguf`t$Size`t$SourceSha", "result`t$ResultName`t$Size`t$ResultSha") + $Runs
    [IO.File]::WriteAllText($table, ($lines -join "`n") + "`n", (New-Object Text.UTF8Encoding $false))
}

try {
    $null = New-Item -ItemType Directory -Force -Path $payload, $data
    [byte[]]$original = 0..63 | ForEach-Object { [byte]$_ }
    [IO.File]::WriteAllBytes($source, $original)
    [byte[]]$edited = $original.Clone(); $edited[3] = 0xab; $edited[40] = 0x01; $edited[41] = 0xff
    $sourceSha = Get-Sha256Hex $original
    $editedSha = Get-Sha256Hex $edited
    $runs = @("3`tab", "40`t01ff")

    # 合うとき: 写しができ、中身は表を当てたもの。元は替わらない
    Write-Table $sourceSha $editedSha $runs
    $r = Install-ZenzEdit -Table $table -Source $source -Directory $data
    Check ($r -eq "edited") "the copy is made when both match ($r)"
    Check ((Test-Path -LiteralPath $result) -and ((Get-Sha256Hex ([IO.File]::ReadAllBytes($result))) -eq $editedSha)) "the copy has the edited bytes"
    Check ((Get-Sha256Hex ([IO.File]::ReadAllBytes($source))) -eq $sourceSha) "the downloaded model is not changed"
    Check (-not (Test-Path -LiteralPath "$result.tmp")) "no temporary file is left"

    # 2 回目 (更新のとき): 前の写しを作り直す
    $r = Install-ZenzEdit -Table $table -Source $source -Directory $data
    Check ($r -eq "edited") "the copy is made again on update ($r)"

    # 元が表と違う: 前の写しも残さない
    Write-Table ("0" * 64) $editedSha $runs
    $r = Install-ZenzEdit -Table $table -Source $source -Directory $data
    Check ($r -like "kept*source*") "a different source keeps the downloaded model ($r)"
    Check (-not (Test-Path -LiteralPath $result)) "a different source leaves no copy (an earlier copy is removed)"

    # 当てた結果が表と違う
    Write-Table $sourceSha ("1" * 64) $runs
    $r = Install-ZenzEdit -Table $table -Source $source -Directory $data
    Check ($r -like "kept*result*") "a different result keeps the downloaded model ($r)"
    Check (-not (Test-Path -LiteralPath $result)) "a different result leaves no copy"

    # 表が壊れている・位置がファイルの外・写しの名前が元と同じ
    foreach ($case in @(@{ Runs = @("3`tab", "x`t01") }, @{ Runs = @("63`tabcd") }, @{ Runs = $runs; Name = "zenz-v3.2-small.gguf" }, @{ Runs = $runs; Name = "..\x.gguf" })) {
        $name = if ($case.Name) { $case.Name } else { "zenz-v3.2-small-hw.gguf" }
        Write-Table $sourceSha $editedSha $case.Runs $name
        $r = Install-ZenzEdit -Table $table -Source $source -Directory $data
        Check ($r -like "kept*") "a broken table keeps the downloaded model ($($case.Runs -join ' ') $name → $r)"
        Check (-not (Test-Path -LiteralPath $result)) "a broken table leaves no copy ($($case.Runs -join ' ') $name)"
        Check ((Get-Sha256Hex ([IO.File]::ReadAllBytes($source))) -eq $sourceSha) "a broken table does not touch the downloaded model"
    }

    # 表が無い (表を配らない版): 何もしない
    Remove-Item -LiteralPath $table -Force
    $r = Install-ZenzEdit -Table $table -Source $source -Directory $data
    Check ($r -eq "no table") "no table, nothing to do ($r)"

    # 取得したモデルと配る表
    if ($Model) {
        $realPayload = Join-Path $root "real"
        $null = New-Item -ItemType Directory -Force -Path $realPayload
        Copy-Item -LiteralPath $Model -Destination (Join-Path $realPayload "zenz-v3.2-small.gguf")
        $realTable = Join-Path (Split-Path $PSScriptRoot -Parent) "zenz_edit.tsv"
        $started = Get-Date
        $r = Install-ZenzEdit -Table $realTable -Source (Join-Path $realPayload "zenz-v3.2-small.gguf") -Directory $data
        $ms = [int]((Get-Date) - $started).TotalMilliseconds
        Check ($r -eq "edited") "the real model gets the edited copy ($r)"
        $expected = ([IO.File]::ReadAllLines($realTable) | Where-Object { $_.StartsWith("result`t") }).Split("`t")[3]
        Check ((Get-FileHash -LiteralPath $result -Algorithm SHA256).Hash.ToLowerInvariant() -eq $expected) "the real copy has the SHA-256 of the table"
        "real model: $r in $ms ms"
    }
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count) { $failures | ForEach-Object { "FAILED: $_" }; exit 1 }
"ok: Install-ZenzEdit"
