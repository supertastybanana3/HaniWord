# Run by the installer as the original unelevated user (2026-10-19, security review #4).
# Copies the conversion server, dictionaries and model from the protected payload in Program Files into %APPDATA%\HaniWord.
# The elevated installer only writes under Program Files; anything in the user's profile is written here, with the user's
# own rights, so links planted in the profile cannot redirect an administrator's writes or deletes.
# -Symbols: the symbol preset chosen in the installer (full / half / marks); empty when the user took the recommended setup
# -Languages: comma-separated accent languages chosen in the installer (fr,de,...); empty for English only
# -Domains: comma-separated domains the user often types, chosen in the installer (law,math,...); empty when none was chosen
param([Parameter(Mandatory=$true)][string]$Payload, [ValidateSet("", "full", "half", "marks")][string]$Symbols = "",
      [ValidatePattern('^([a-z]+(,[a-z]+)*)?$')][string]$Languages = "",
      [ValidatePattern('^([a-z]+(,[a-z]+)*)?$')][string]$Domains = "")
$ErrorActionPreference = "Stop"

if (-not ("HaniWordInstallToken" -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Security.Principal;
public static class HaniWordInstallToken {
    [DllImport("advapi32.dll", SetLastError=true)]
    static extern bool GetTokenInformation(IntPtr token, int kind, out int value, int size, out int written);
    public static void RequireUnelevated() {
        using (var identity = WindowsIdentity.GetCurrent()) {
            int value, written;
            if (!GetTokenInformation(identity.Token, 20, out value, 4, out written) || value != 0)
                throw new InvalidOperationException("User files must be installed as the original unelevated user");
        }
    }
}
'@
}
[HaniWordInstallToken]::RequireUnelevated()

function Test-Linked([IO.FileSystemInfo]$Item) { [bool]($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) }

# The payload must be the protected copy under Program Files\HaniWord\Releases\<version>\user-files
$protectedRoot = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)) "HaniWord"
$Payload = [IO.Path]::GetFullPath($Payload).TrimEnd('\')
if ([IO.Path]::GetFileName($Payload) -ne "user-files" -or
    [IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($Payload)) -ne "$protectedRoot\Releases") { throw "Unexpected payload location" }
for ($item = Get-Item -LiteralPath $Payload -Force; $null -ne $item; $item = $item.Parent) {
    if (Test-Linked $item) { throw "Linked payload path rejected" }
}

# Target: this user's %APPDATA%\HaniWord. No link anywhere on the way, and none inside it
$appData = [IO.Path]::GetFullPath($env:APPDATA).TrimEnd('\')
$target = Join-Path $appData "HaniWord"
for ($item = Get-Item -LiteralPath $appData -Force; $null -ne $item; $item = $item.Parent) {
    if (Test-Linked $item) { throw "Linked profile path rejected" }
}
if (Test-Path -LiteralPath $target) {
    if (Test-Linked (Get-Item -LiteralPath $target -Force)) { throw "Linked data folder rejected" }
} else {
    $null = New-Item -ItemType Directory -Path $target
}

function Assert-NoLinkBelow([string]$Path) {
    # every existing folder between the data folder and Path (inclusive) must be a real folder
    $relative = $Path.Substring($target.Length).TrimStart('\')
    $current = $target
    foreach ($part in ($relative -split '\\' | Where-Object { $_ })) {
        $current = Join-Path $current $part
        if (Test-Path -LiteralPath $current) {
            if (Test-Linked (Get-Item -LiteralPath $current -Force)) { throw "Linked entry rejected: $current" }
        }
    }
}

# Files that older versions placed in %APPDATA%\HaniWord and that now live only in Program Files
foreach ($name in @("launcher.exe","ui.exe","launch.vbs","setup_tasks.ps1","remove_tasks.ps1","azookey.dll","azookey32.dll","azookey-settings.exe","tex_commands.txt")) {
    $old = Join-Path $target $name
    if (Test-Path -LiteralPath $old) {
        Assert-NoLinkBelow $old
        Remove-Item -LiteralPath $old -Force
    }
}

# The domain dictionaries (domain\) hold only files from the payload: drop the old set first, so that a dictionary or table
# removed in this version does not stay behind and get read. Nothing of the user's lives there.
$domain = Join-Path $target "domain"
if (Test-Path -LiteralPath $domain) {
    Assert-NoLinkBelow $domain
    foreach ($item in Get-ChildItem -LiteralPath $domain -Recurse -Force) {
        if (Test-Linked $item) { throw "Linked entry rejected: $($item.FullName)" }
    }
    Remove-Item -LiteralPath $domain -Recurse -Force
}

# Copy the payload (program files only; settings and learning data are not in it and are never overwritten)
$copied = 0
foreach ($file in Get-ChildItem -LiteralPath $Payload -Recurse -File -Force) {
    if (Test-Linked $file) { throw "Linked payload file rejected" }
    $relative = $file.FullName.Substring($Payload.Length).TrimStart('\')
    $destination = Join-Path $target $relative
    $directory = [IO.Path]::GetDirectoryName($destination)
    Assert-NoLinkBelow $directory
    if (-not (Test-Path -LiteralPath $directory)) { $null = New-Item -ItemType Directory -Path $directory }
    Assert-NoLinkBelow $destination
    Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    $copied++
}
if ($copied -eq 0) { throw "Empty payload" }

# 2026-12-04: the conversion model HaniWord uses is the downloaded zenz-v3.2-small with HaniWord's changes (CC BY-SA 4.0).
# zenz_edit.tsv (in the payload) names the source and the result (file name, size, SHA-256) and lists byte runs to write
# (offset, new bytes in hex). The result is written next to the user's copy of the model only when both the source and the result
# match the table. On any mismatch or error no result is left behind and the server keeps reading the downloaded model; the
# installation goes on either way. The downloaded model itself is never changed (Setup reuses it by its SHA-256).
function Get-Sha256Hex([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}

function Install-ZenzEdit([string]$Table, [string]$Source, [string]$Directory) {
    $result = $null
    $temp = $null
    try {
        if (-not (Test-Path -LiteralPath $Table -PathType Leaf)) { return "no table" }
        $from = $null; $to = $null
        $runs = New-Object System.Collections.Generic.List[string[]]
        foreach ($line in [IO.File]::ReadAllLines($Table, [Text.Encoding]::UTF8)) {
            if ($line -eq "" -or $line.StartsWith("#")) { continue }
            [string[]]$fields = $line.Split("`t")
            if ($fields[0] -eq "source" -and $fields.Count -eq 4) { $from = $fields }
            elseif ($fields[0] -eq "result" -and $fields.Count -eq 4) { $to = $fields }
            elseif ($fields.Count -eq 2 -and $fields[0] -match '^\d{1,12}$' -and $fields[1] -match '^([0-9a-f]{2}){1,4096}$') { $runs.Add($fields) }
            else { throw "Unexpected line in the table" }
        }
        if ($null -eq $from -or $null -eq $to -or $runs.Count -eq 0) { throw "Incomplete table" }
        foreach ($field in @($from[1], $to[1])) { if ($field -notmatch '^[A-Za-z0-9._-]+\.gguf$') { throw "Unexpected file name in the table" } }
        if ($from[1] -eq $to[1]) { throw "The result must not replace the downloaded model" }
        foreach ($field in @($from[2], $to[2])) { if ($field -notmatch '^\d{1,12}$') { throw "Unexpected size in the table" } }
        foreach ($field in @($from[3], $to[3])) { if ($field -notmatch '^[0-9a-f]{64}$') { throw "Unexpected SHA-256 in the table" } }
        $result = Join-Path $Directory $to[1]
        $temp = "$result.tmp"
        foreach ($path in @($result, $temp)) {
            if (Test-Path -LiteralPath $path) {
                if (Test-Linked (Get-Item -LiteralPath $path -Force)) { throw "Linked entry rejected: $path" }
                # the copy of an earlier install goes first: a mismatch below must leave no copy
                Remove-Item -LiteralPath $path -Force
            }
        }
        if ([IO.Path]::GetFileName($Source) -ne $from[1]) { throw "Unexpected source" }
        $bytes = [IO.File]::ReadAllBytes($Source)
        if ($bytes.Length -ne [int64]$from[2] -or (Get-Sha256Hex $bytes) -ne $from[3]) { return "kept the downloaded model: the source does not match" }
        foreach ($run in $runs) {
            $offset = [int64]$run[0]
            $count = $run[1].Length / 2
            if ($offset + $count -gt $bytes.Length) { throw "A run lies outside the file" }
            for ($i = 0; $i -lt $count; $i++) { $bytes[$offset + $i] = [Convert]::ToByte($run[1].Substring(2 * $i, 2), 16) }
        }
        if ($bytes.Length -ne [int64]$to[2] -or (Get-Sha256Hex $bytes) -ne $to[3]) { return "kept the downloaded model: the result does not match" }
        [IO.File]::WriteAllBytes($temp, $bytes)
        Move-Item -LiteralPath $temp -Destination $result
        return "edited"
    } catch {
        if ($result -and (Test-Path -LiteralPath $result) -and -not (Test-Linked (Get-Item -LiteralPath $result -Force))) {
            Remove-Item -LiteralPath $result -Force -ErrorAction SilentlyContinue
        }
        return "kept the downloaded model: $($_.Exception.Message)"
    } finally {
        if ($temp -and (Test-Path -LiteralPath $temp) -and -not (Test-Linked (Get-Item -LiteralPath $temp -Force))) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        }
    }
}
# Read from the protected payload copy (checked by Setup), written into the user's data folder
$null = Install-ZenzEdit -Table (Join-Path $Payload "zenz_edit.tsv") -Source (Join-Path $Payload "zenz-v3.2-small.gguf") -Directory $target

# A new install or update tries the GPU (and the AVX2 CPU build) again: drop the markers the launcher leaves after a server crashed while loading
foreach ($name in @("backend_failed.txt", "cpu_avx2_failed.txt")) {
    $marker = Join-Path $target $name
    if (Test-Path -LiteralPath $marker) {
        Assert-NoLinkBelow $marker
        Remove-Item -LiteralPath $marker -Force
    }
}

# Settings chosen in the installer: the launcher folds install_choices.json into settings.json at its next start and deletes it
$chosen = @{}
if ($Symbols) {
    $all = '!"#$%&''()*+:;<=>?@\^_`{|}~'
    $chosen.fullwidth_symbols = switch ($Symbols) { "full" { $all } "half" { "" } "marks" { "!?~" } }
}
if ($Languages) {
    [string[]]$codes = $Languages.Split(',')
    foreach ($code in $codes) {
        if ($code -notin @("fr","de","es","it","pt","nordic","pl","cs","tr","pinyin")) { throw "Unknown language: $code" }
    }
    $chosen.latin_languages = $codes
}
# Only the domains this payload ships (domain\domains.txt, the list the conversion server reads; the installer page shows the same ones).
# The key is left out when none was chosen
if ($Domains) {
    $listFile = Join-Path $Payload "domain\domains.txt"
    $published = @()
    if (Test-Path -LiteralPath $listFile) {
        $published = @(Get-Content -LiteralPath $listFile -Encoding utf8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.Contains("#") })
    }
    [string[]]$names = $Domains.Split(',')
    foreach ($name in $names) {
        if ($name -notin $published) { throw "Unknown domain: $name" }
    }
    $chosen.domains_focus = $names
}
if ($chosen.Count -gt 0) {
    $choices = Join-Path $target "install_choices.json"
    Assert-NoLinkBelow $choices
    $json = $chosen | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($choices, $json, (New-Object Text.UTF8Encoding($false)))
}
Write-Output "Installed $copied files into $target"
