# Builds the Archipelago data.win for every game version in vanilla\ (vanilla\<version>.win is that version's own
# data.win, e.g. vanilla\2.2.4.win) into build\patched\<version>.win, then writes the client's patches (one per version)
# into the apworld. Rebuild the apworld after this (build_apworld.ps1).
# If game\ holds a copy of one of those versions (its own data.win kept as game\data.win.VANILLA), its patched data.win
# also goes to game\data.win, so that copy can be started for testing.
# Usage: build_game.ps1 [-Cli <path to UndertaleModCli.exe>]
#   The UndertaleModTool CLI defaults to ..\tools\cli\UndertaleModCli.exe (next to this folder).
param([string]$Cli = "")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Cli) { $Cli = Join-Path (Split-Path -Parent $root) "tools\cli\UndertaleModCli.exe" }
if (-not (Test-Path $Cli)) { throw "UndertaleModCli.exe not found at $Cli (pass -Cli)" }
$vanillas = @(Get-ChildItem (Join-Path $root "vanilla") -Filter "*.win" -ErrorAction SilentlyContinue)
if (-not $vanillas) { throw "put each supported game version's own data.win at vanilla\<version>.win (e.g. vanilla\2.2.4.win)" }
$outDir = Join-Path $root "build\patched"
New-Item -ItemType Directory -Force $outDir | Out-Null
Get-ChildItem $outDir -Filter "*.win" | Remove-Item -Force
$env:FB3AP_ROOT = $root
foreach ($v in $vanillas) {
    $ver = $v.BaseName
    "--- $ver"
    $ErrorActionPreference = "Continue"
    $out = & $Cli load $v.FullName -s (Join-Path $root "scripts\ap_patch.csx") -o (Join-Path $outDir "$ver.win") -f 2>&1 |
        ForEach-Object { "$_" } | Where-Object { $_ -notmatch 'Writing chunk|Flushing' }
    $ErrorActionPreference = "Stop"
    if (-not ($out -match 'AP PATCH APPLIED')) { $out | Select-Object -Last 40; throw "patch failed for $ver" }
    $out | Where-Object { $_ -match 'Save suffix|Unlock text|oAP events|Hook|APPLIED' }
}

# the test copy in game\
$g = Join-Path $root "game"
$gv = Join-Path $g "data.win.VANILLA"
if (Test-Path $gv) {
    $h = (Get-FileHash $gv).Hash
    $match = $vanillas | Where-Object { (Get-FileHash $_.FullName).Hash -eq $h } | Select-Object -First 1
    $running = Get-Process Frickbears3 -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($g) }
    if (-not $match) { "game\ holds a version that isn't in vanilla\: game\data.win left as it was" }
    elseif ($running) { "the game in game\ is running: game\data.win left as it was" }
    else {
        Copy-Item (Join-Path $outDir "$($match.BaseName).win") (Join-Path $g "data.win") -Force
        "game\data.win: the $($match.BaseName) build"
    }
}

python -I (Join-Path $root "scripts\make_patch.py")
if ($LASTEXITCODE -ne 0) { throw "make_patch failed" }
