# Steering and pedals before and after: runs feel_bench.gd on an old commit and on this folder, then draws the pictures.
#   powershell -File game\player\test\feel_bench.ps1 -Out C:\some\folder [-Before 319bf34] [-PlotOnly]
param([Parameter(Mandatory)][string]$Out, [string]$Before = '319bf34', [switch]$PlotOnly,
    [string]$Engine = 'C:\Users\osull\dvsa\featherstone\engine\win\Godot_v4.8-stable_win64_console.exe', [string]$Git = 'C:\Program Files\Git\cmd\git.exe')
$game = Split-Path (Split-Path $PSScriptRoot)
New-Item -ItemType Directory -Force "$Out\bench", "$Out\appdata" | Out-Null
function Run($tree, $tag) {
    $env:APPDATA = "$Out\appdata"          # never the player's own files
    foreach ($a in "--headless --xr-mode off --path `"$tree`" --import", "--headless --xr-mode off --path `"$tree`" --fixed-fps 90 -s res://player/test/feel_bench.gd -- `"--out=$Out\bench`" --tag=$tag --mute --nosave") {
        $p = Start-Process $Engine $a -PassThru -NoNewWindow -RedirectStandardOutput "$Out\bench-$tag.txt" -RedirectStandardError "$Out\bench-$tag.err"; $null = $p.Handle
        if (-not $p.WaitForExit(240000)) { taskkill /T /F /PID $p.Id | Out-Null; throw "$tag timed out" }
    }
}
if (-not $PlotOnly) {
    $old = "$Out\before"; New-Item -ItemType Directory -Force $old | Out-Null
    & $Git -C (Split-Path $game) archive --format=zip -o "$Out\before.zip" $Before game/player game/ui game/project.godot game/main.tscn
    Expand-Archive "$Out\before.zip" $old -Force
    Copy-Item "$PSScriptRoot\feel_bench.gd" "$old\game\player\test\" -Force
    Run "$old\game" 'old'; Run $game 'new'
}

Add-Type -AssemblyName System.Drawing
$ink = [Drawing.ColorTranslator]::FromHtml('#191919'); $dim = [Drawing.ColorTranslator]::FromHtml('#666666')
$pens = @{ old = '#f47230'; new = '#257de0' }
$big = New-Object Drawing.Font 'Segoe UI', 13, ([Drawing.FontStyle]::Bold); $small = New-Object Drawing.Font 'Segoe UI', 10
$bmp = New-Object Drawing.Bitmap 1500, 1290; $G = [Drawing.Graphics]::FromImage($bmp); $G.Clear([Drawing.Color]::White); $G.SmoothingMode = 'AntiAlias'; $G.TextRenderingHint = 'AntiAliasGridFit'
$inkB = New-Object Drawing.SolidBrush $ink; $dimB = New-Object Drawing.SolidBrush $dim
function Panel($col, $row, $title, $file, $x, $y, [double]$x0, [double]$x1, [double]$y0, [double]$y1, [double]$dx, [double]$dy, $xname) {
    $l = 70 + $col * 750; $t = 100 + $row * 400; $wd = 640; $ht = 270
    $G.DrawString($title, $big, $inkB, $l - 40, $t - 48)
    $grid = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml('#e4e4e4')), 1
    for ($v = $y0; $v -le $y1 + 1e-6; $v += $dy) { $py = $t + $ht * (1 - ($v - $y0) / ($y1 - $y0)); $G.DrawLine($grid, $l, $py, $l + $wd, $py); $s = "$([math]::Round($v,1))"; $G.DrawString($s, $small, $dimB, $l - 8 - $G.MeasureString($s, $small).Width, $py - 9) }
    for ($v = $x0; $v -le $x1 + 1e-6; $v += $dx) { $G.DrawString("$([math]::Round($v,2))", $small, $dimB, $l + $wd * ($v - $x0) / ($x1 - $x0) - 6, $t + $ht + 4) }
    $G.DrawString($xname, $small, $dimB, $l + $wd - $G.MeasureString($xname, $small).Width, $t + $ht + 22)
    $n = 0
    foreach ($tag in 'old', 'new') {
        $rows = Import-Csv "$Out\bench\$tag-$file.csv"; $k = if ($y -eq 'err') { 100 } else { 1 }
        $pts = foreach ($r in $rows) { $xv = [double]$r.$x; if ($xv -ge $x0 -and $xv -le $x1) { New-Object Drawing.PointF ($l + $wd * ($xv - $x0) / ($x1 - $x0)), ($t + $ht * (1 - ([math]::Max($y0, [math]::Min($y1, $k * [double]$r.$y)) - $y0) / ($y1 - $y0))) } }
        $pen = New-Object Drawing.Pen ([Drawing.ColorTranslator]::FromHtml($pens[$tag])), 2; $pen.LineJoin = 'Round'
        $G.DrawLines($pen, [Drawing.PointF[]]$pts)
        $lx = $l + $n * 100; $G.DrawLine($pen, $lx, $t - 12, $lx + 22, $t - 12); $G.DrawString(@('Before', 'After')[$n], $small, $inkB, $lx + 26, $t - 21); $n++
    }
}
$G.DrawString('Made-up hands and a made-up driver through the real game code. Not a person.', $small, $dimB, 30, 14)
Panel 0 0 'Left junction, one hand: cm from the line (+ right)' 'left-one' 't' 'err' 0 14 -60 60 2 20 'seconds'
Panel 1 0 'Left junction, one hand: steering wheel, degrees' 'left-one' 't' 'wheel' 0 14 -300 100 2 100 'seconds'
Panel 0 1 'Roundabout, both hands lost for 0.2 and 0.6 s: cm from the line' 'roundabout-blind' 't' 'err' 0 18 -140 60 3 40 'seconds'
Panel 1 1 'Letting go at 20 mph: road wheels, share of full lock' 'letgo-20' 't' 'steer' 0 2 -0.1 0.5 0.25 0.1 'seconds'
Panel 0 2 'Speed a steady go trigger settles at, mph' 'cruise' 'trigger' 'mph' 0 1 0 90 0.1 10 'trigger, share of full pull'
Panel 1 2 'Gentle stop from 30 mph, brake trigger 0.35: m/s2' 'stop-35' 't' 'accel' 0 14 -3 0.5 2 0.5 'seconds'
$bmp.Save("$Out\before-after.png"); $G.Dispose(); "$Out\before-after.png"
