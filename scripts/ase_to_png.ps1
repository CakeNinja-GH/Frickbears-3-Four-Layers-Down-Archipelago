# Converts a simple Aseprite file (RGBA, frame 0, normal-blend layers) to PNG. No Aseprite install needed.
# Usage: ase_to_png.ps1 -In file.ase -Out file.png
param([string]$In, [string]$Out)
Add-Type -AssemblyName System.Drawing
$b = [IO.File]::ReadAllBytes($In)
if ([BitConverter]::ToUInt16($b, 4) -ne 0xA5E0) { throw "$In is not an .ase file" }
$W = [BitConverter]::ToUInt16($b, 8); $H = [BitConverter]::ToUInt16($b, 10); $depth = [BitConverter]::ToUInt16($b, 12)
if ($depth -ne 32) { throw "only RGBA .ase files are supported (this one is $depth-bit)" }
$canvas = New-Object 'double[]' ($W * $H * 4)   # premultiplied-free straight RGBA, 0..1
$layers = @()
$p = 128
$fbytes = [BitConverter]::ToUInt32($b, $p); $nOld = [BitConverter]::ToUInt16($b, $p + 6); $nNew = [BitConverter]::ToUInt32($b, $p + 12)
$n = if ($nNew -ne 0) { $nNew } else { $nOld }
$q = $p + 16
$cels = @()
for ($c = 0; $c -lt $n; $c++) {
    $sz = [BitConverter]::ToUInt32($b, $q); $ty = [BitConverter]::ToUInt16($b, $q + 4)
    if ($ty -eq 0x2004) {
        $layers += [pscustomobject]@{ Visible = (([BitConverter]::ToUInt16($b, $q + 6)) -band 1) -eq 1; Opacity = $b[$q + 18] / 255.0; Blend = [BitConverter]::ToUInt16($b, $q + 16) }
    }
    elseif ($ty -eq 0x2005) {
        $ct = [BitConverter]::ToUInt16($b, $q + 13)
        if ($ct -ne 2 -and $ct -ne 0) { throw "cel type $ct not supported" }
        $cw = [BitConverter]::ToUInt16($b, $q + 22); $ch = [BitConverter]::ToUInt16($b, $q + 24)
        $data = New-Object byte[] ($cw * $ch * 4)
        if ($ct -eq 2) {
            $ms = New-Object IO.MemoryStream -ArgumentList $b, ([int]$q + 28), ([int]$sz - 28)   # skip the 2-byte zlib header
            $ds = New-Object IO.Compression.DeflateStream($ms, [IO.Compression.CompressionMode]::Decompress)
            $read = 0; while ($read -lt $data.Length) { $r = $ds.Read($data, $read, $data.Length - $read); if ($r -le 0) { break }; $read += $r }
            $ds.Dispose()
        } else { [Array]::Copy($b, $q + 26, $data, 0, $data.Length) }
        $cels += [pscustomobject]@{ Layer = [BitConverter]::ToUInt16($b, $q + 6); X = [BitConverter]::ToInt16($b, $q + 8); Y = [BitConverter]::ToInt16($b, $q + 10); Opacity = $b[$q + 12] / 255.0; W = $cw; H = $ch; Data = $data }
    }
    $q += $sz
}
foreach ($cel in ($cels | Sort-Object Layer)) {
    $L = $layers[$cel.Layer]
    if (-not $L.Visible) { continue }
    if ($L.Blend -ne 0) { Write-Warning "layer $($cel.Layer) uses blend mode $($L.Blend); drawn as normal" }
    $op = $L.Opacity * $cel.Opacity
    for ($y = 0; $y -lt $cel.H; $y++) { for ($x = 0; $x -lt $cel.W; $x++) {
        $cx = $cel.X + $x; $cy = $cel.Y + $y
        if ($cx -lt 0 -or $cy -lt 0 -or $cx -ge $W -or $cy -ge $H) { continue }
        $s = ($y * $cel.W + $x) * 4; $a = $cel.Data[$s + 3] / 255.0 * $op
        if ($a -le 0) { continue }
        $d = ($cy * $W + $cx) * 4; $da = $canvas[$d + 3]; $oa = $a + $da * (1 - $a)
        for ($k = 0; $k -lt 3; $k++) { $canvas[$d + $k] = (($cel.Data[$s + $k] / 255.0) * $a + $canvas[$d + $k] * $da * (1 - $a)) / $oa }
        $canvas[$d + 3] = $oa
    } }
}
$bmp = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
for ($y = 0; $y -lt $H; $y++) { for ($x = 0; $x -lt $W; $x++) {
    $d = ($y * $W + $x) * 4
    $bmp.SetPixel($x, $y, [System.Drawing.Color]::FromArgb([int][Math]::Round($canvas[$d + 3] * 255), [int][Math]::Round($canvas[$d] * 255), [int][Math]::Round($canvas[$d + 1] * 255), [int][Math]::Round($canvas[$d + 2] * 255)))
} }
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
"$Out  ${W}x$H  layers=$($layers.Count) cels=$($cels.Count)"
