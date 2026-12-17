# Packs apworld\frickbears3_4ld into build\frickbears3_4ld.apworld (zip with forward-slash entry names;
# PowerShell 5.1's Compress-Archive writes backslashes, which Python's zipimport can't read).
# -Install also copies it into the Archipelago custom_worlds folder.
param([switch]$Install)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src = Join-Path $root 'apworld\frickbears3_4ld'
$outDir = Join-Path $root 'build'
New-Item -ItemType Directory -Force $outDir | Out-Null
$out = Join-Path $outDir 'frickbears3_4ld.apworld'
if (Test-Path $out) { Remove-Item $out -Force }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open($out, 'Create')
try {
    Get-ChildItem $src -Recurse -File | Where-Object { $_.FullName -notmatch '__pycache__' } | ForEach-Object {
        $rel = 'frickbears3_4ld/' + $_.FullName.Substring($src.Length + 1).Replace('\', '/')
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, $rel)
    }
} finally { $zip.Dispose() }
"Built $out"
if ($Install) {
    $dest = 'C:\ProgramData\Archipelago\custom_worlds\frickbears3_4ld.apworld'
    Copy-Item $out $dest -Force
    "Installed to $dest"
}
