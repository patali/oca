# Draws oca's icon (the five-bar mark on a dark plate) and writes it as assets\oca.ico, with
# one picture for each size Windows asks for, and as assets\oca.icns for the Mac. Run it again
# after changing the drawing.
#   -Preview <file.png>   also save the pictures side by side, to look at
param([string]$Out = (Join-Path $PSScriptRoot '..\assets\oca.ico'), [string]$Preview)
Add-Type -AssemblyName System.Drawing

function New-Color([int]$rgb, [int]$alpha = 255) {
    [System.Drawing.Color]::FromArgb($alpha, ($rgb -shr 16) -band 0xFF, ($rgb -shr 8) -band 0xFF, $rgb -band 0xFF)
}
function Mix([System.Drawing.Color]$a, [System.Drawing.Color]$b, [double]$t) {
    [System.Drawing.Color]::FromArgb(255, [int]($a.R + ($b.R - $a.R) * $t), [int]($a.G + ($b.G - $a.G) * $t), [int]($a.B + ($b.B - $a.B) * $t))
}
function Rounded([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); $p
}

$mint = New-Color 0x35e0b0
$sky = New-Color 0x4cc9f0

function Draw-Icon([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $g.Clear([System.Drawing.Color]::Transparent)
    # The plate: a dark rounded square, a little lighter at the top.
    $plate = Rounded 0 0 $size $size ($size * 0.225)
    $fill = New-Object System.Drawing.Drawing2D.LinearGradientBrush ([System.Drawing.PointF]::new(0, 0)), ([System.Drawing.PointF]::new(0, $size)), (New-Color 0x1b212c), (New-Color 0x0b0d12)
    $g.FillPath($fill, $plate)
    if ($size -ge 32) {
        $w = [Math]::Max(1.0, $size / 96.0)
        $edge = New-Object System.Drawing.Pen (New-Color 0xffffff 26), $w
        $inner = Rounded ($w / 2) ($w / 2) ($size - $w) ($size - $w) ($size * 0.225 - $w / 2)
        $g.DrawPath($edge, $inner); $edge.Dispose(); $inner.Dispose()
    }
    if ($size -le 24) {
        # Small sizes: bars set on whole pixels so they stay sharp, and only three of them
        # where five do not fit.
        $g.SmoothingMode = 'None'; $g.PixelOffsetMode = 'Default'
        $plan = switch ($size) { 16 { @{ w = 2; gap = 2; h = 6, 10, 4 } } 20 { @{ w = 2; gap = 1; h = 6, 10, 14, 8, 4 } } default { @{ w = 2; gap = 2; h = 6, 12, 16, 10, 4 } } }
        $n = $plan.h.Count
        $left = [int](($size - ($plan.w * $n + $plan.gap * ($n - 1))) / 2)
        for ($i = 0; $i -lt $n; $i++) {
            $brush = New-Object System.Drawing.SolidBrush (Mix $mint $sky ($i / ($n - 1.0)))
            $g.FillRectangle($brush, $left + $i * ($plan.w + $plan.gap), [int](($size - $plan.h[$i]) / 2), $plan.w, $plan.h[$i])
            $brush.Dispose()
        }
    } else {
        $heights = 0.34, 0.72, 1.0, 0.58, 0.28
        $across = $size * 0.62; $step = $across / 5; $left = ($size - $across) / 2
        for ($i = 0; $i -lt 5; $i++) {
            $pen = New-Object System.Drawing.Pen (Mix $mint $sky ($i / 4.0)), ([single]($size * 0.074))
            $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
            $x = [single]($left + $step * ($i + 0.5)); $half = [single]($size * $heights[$i] * 0.27)
            $g.DrawLine($pen, $x, [single]($size / 2 - $half), $x, [single]($size / 2 + $half))
            $pen.Dispose()
        }
    }
    $fill.Dispose(); $plate.Dispose(); $g.Dispose()
    $bmp
}

# One picture as an icon file wants it: a PNG for the largest, otherwise a bitmap stored
# bottom row first, followed by an (unused, all visible) one-bit mask.
function Icon-Bytes([System.Drawing.Bitmap]$bmp) {
    $size = $bmp.Width
    $ms = New-Object System.IO.MemoryStream
    if ($size -ge 256) { $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); return , $ms.ToArray() }
    $w = New-Object System.IO.BinaryWriter $ms
    $maskRow = [int]([Math]::Floor(($size + 31) / 32) * 4)
    $w.Write([uint32]40); $w.Write([int32]$size); $w.Write([int32]($size * 2)); $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]0); $w.Write([uint32]($size * $size * 4 + $maskRow * $size)); $w.Write([int32]0); $w.Write([int32]0); $w.Write([uint32]0); $w.Write([uint32]0)
    $rect = New-Object System.Drawing.Rectangle 0, 0, $size, $size
    $data = $bmp.LockBits($rect, 'ReadOnly', [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $row = New-Object byte[] ($size * 4)
    for ($y = $size - 1; $y -ge 0; $y--) {
        [System.Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($data.Scan0, $y * $data.Stride), $row, 0, $row.Length)
        $w.Write($row)
    }
    $bmp.UnlockBits($data)
    $w.Write((New-Object byte[] ($maskRow * $size)))
    $w.Flush()
    , $ms.ToArray()
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$pictures = foreach ($s in $sizes) { Draw-Icon $s }
$images = foreach ($p in $pictures) { , (Icon-Bytes $p) }

$dir = Split-Path -Parent $Out
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
$file = [System.IO.File]::Create((Join-Path (Resolve-Path $dir) (Split-Path -Leaf $Out)))
$w = New-Object System.IO.BinaryWriter $file
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $edge = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
    $w.Write([byte]$edge); $w.Write([byte]$edge); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($bytes in $images) { $w.Write($bytes) }
$w.Flush(); $file.Dispose()
"wrote $Out ($($sizes.Count) sizes, $((Get-Item $Out).Length) bytes)"

# The Mac's icon file: 'icns', the length of the whole, then for each picture its four-letter
# kind, its length and a PNG. Numbers have their highest byte first. Mac icons leave a margin
# around the plate, a tenth of the width on each side.
function Write-Big([IO.BinaryWriter]$to, [uint32]$n) { $b = [BitConverter]::GetBytes($n); [Array]::Reverse($b); $to.Write($b) }
$macOut = [IO.Path]::ChangeExtension($Out, '.icns')
$kinds = [ordered]@{ ic11 = 32; ic12 = 64; ic07 = 128; ic13 = 256; ic08 = 256; ic14 = 512; ic09 = 512; ic10 = 1024 }
$entries = foreach ($kind in $kinds.Keys) {
    $edge = $kinds[$kind]; $inner = [int]($edge * 0.8046875); $at = [int](($edge - $inner) / 2)
    $plate = Draw-Icon $inner
    $page = New-Object System.Drawing.Bitmap $edge, $edge, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($page); $g.DrawImageUnscaled($plate, $at, $at); $g.Dispose()
    $png = New-Object IO.MemoryStream; $page.Save($png, [System.Drawing.Imaging.ImageFormat]::Png)
    $page.Dispose(); $plate.Dispose()
    , @{ Kind = $kind; Bytes = $png.ToArray() }
}
$file = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $file
$w.Write([Text.Encoding]::ASCII.GetBytes('icns')); Write-Big $w (8 + ($entries | ForEach-Object { 8 + $_.Bytes.Length } | Measure-Object -Sum).Sum)
foreach ($e in $entries) { $w.Write([Text.Encoding]::ASCII.GetBytes($e.Kind)); Write-Big $w (8 + $e.Bytes.Length); $w.Write([byte[]]$e.Bytes) }
$w.Flush(); [IO.File]::WriteAllBytes($macOut, $file.ToArray())
"wrote $macOut ($($entries.Count) sizes, $((Get-Item $macOut).Length) bytes)"

if ($Preview) {
    # Each size as drawn, on a light and on a dark ground, with the small ones also enlarged.
    $sheet = New-Object System.Drawing.Bitmap 1000, 420
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $g.Clear((New-Color 0xf3f3f3)); $g.FillRectangle((New-Object System.Drawing.SolidBrush (New-Color 0x202020)), 0, 210, 1000, 210)
    $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
    foreach ($top in 10, 220) {
        $x = 10
        foreach ($p in $pictures) { if ($p.Width -le 128) { $g.DrawImage($p, $x, $top, $p.Width, $p.Height); $x += $p.Width + 12 } }
        $x += 10
        foreach ($p in $pictures) { if ($p.Width -le 32) { $g.DrawImage($p, $x, $top, $p.Width * 4, $p.Height * 4); $x += $p.Width * 4 + 12 } }
    }
    $g.Dispose(); $sheet.Save($Preview); $sheet.Dispose()
    "wrote $Preview"
}
foreach ($p in $pictures) { $p.Dispose() }
