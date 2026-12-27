# Is the game getting slower, and which commit did it? Script time, about a minute a commit, nothing on screen.
#   speed.ps1                      measures origin/smooth and compares it with the commit measured before it
#   speed.ps1 -Commit <id>         that commit instead          -Against <id>   compare with this one
#   speed.ps1 -Blame               when something got slower: halves the commits in between until it has the one that did it
# It works in a folder of its own (-Work) and keeps the numbers there in history.csv. It starts nothing while one of the -Flags exists,
# the learner's game is open, or less than 3.5 GB of memory is free.
param([string]$Commit = 'origin/smooth', [string]$Against = '', [switch]$Blame, [int]$Runs = 3,
    [string]$Work = "$env:TEMP\featherstone-speed", [string]$Engine = '', [string[]]$Flags = @())
$ErrorActionPreference = 'Stop'
$git = 'C:\Program Files\Git\cmd\git.exe'
$repo = Split-Path (Split-Path (Split-Path $PSScriptRoot))
if (-not $Engine) { $Engine = "$repo\engine\win\Godot_v4.8-stable_win64_console.exe" }
$tree = "$Work\tree"; $csv = "$Work\history.csv"
[void][IO.Directory]::CreateDirectory("$Work\saves")
$env:APPDATA = "$Work\saves"                      # never the learner's own

function Wait-Free {
    while (@($Flags | Where-Object { Test-Path $_ }).Count -or (Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" | Where-Object { $_.CommandLine -match '--log-file' }) -or
        (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 3.5MB) { Start-Sleep 5 }      # that number is in KB: 3.5 GB
}
function Invoke-Engine([string]$Line, [string]$Log, [int]$Limit = 90) {
    while ($true) {
        Wait-Free
        $p = Start-Process $Engine -ArgumentList "--headless --xr-mode off --path `"$tree\game`" $Line" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Work\$Log.log" -RedirectStandardError "$Work\$Log.err"
        $null = $p.Handle; $clock = [Diagnostics.Stopwatch]::StartNew(); $again = $false
        while (-not $p.WaitForExit(1000)) {
            if (@($Flags | Where-Object { $_ -match 'DRIVING' -and (Test-Path $_) }).Count) { $again = $true }
            if ($again -or $clock.Elapsed.TotalSeconds -gt $Limit) { taskkill /PID $p.Id /T /F | Out-Null; break }
        }
        if (-not $again) { return $clock.Elapsed.TotalSeconds -le $Limit }
    }
}
function Read-History([string]$id) {
    $h = @{}
    if (Test-Path $csv) { foreach ($q in Import-Csv $csv) { if ($q.commit -eq $id) { $h[$q.what] = [double]$q.ms } } }
    $h
}
function Measure-Commit([string]$id) {
    $h = Read-History $id
    if ($h.Count) { return $h }
    if (-not (Test-Path $tree)) { & $git -C $repo worktree add -q --detach $tree $id } else { & $git -C $tree checkout -q -f --detach $id }
    foreach ($n in 'hitches.gd', 'speed.gd') { Copy-Item "$PSScriptRoot\$n" "$tree\game\player\test\$n" -Force }
    [void](Invoke-Engine '--import' 'import' 300)
    $u = $Work -replace '\\', '/'; $all = @()
    foreach ($i in 1..$Runs) {
        $v = "$Work\run$i.var"; if (Test-Path $v) { Remove-Item $v -Confirm:$false }
        [void](Invoke-Engine "--fixed-fps 90 -s res://player/test/speed.gd -- --manual --mute --nosave --flat --onethread --save=$u/run$i.var" "run$i")
        if (-not (Test-Path $v)) { Write-Host "  $id could not be measured, see $Work\run$i.err"; return @{} }
        $all += "$u/run$i.var"
    }
    [void](Invoke-Engine "-s res://player/test/speed.gd -- --merge=$($all -join ',')" 'merged')
    $when = & $git -C $repo log -1 --format=%cI $id
    foreach ($q in Get-Content "$Work\merged.log") {
        if ($q -match '^SPEED (\S+) ms ([\d.]+)') { $h[$Matches[1]] = [double]$Matches[2]; [pscustomobject]@{commit = $id; when = $when; what = $Matches[1]; ms = $Matches[2] } | Export-Csv $csv -Append -NoTypeInformation -Encoding utf8 }
        if ($q -match '^FRAMES .* ([1-9]\d*)$') { Write-Host "  note: $q" }
    }
    $h
}
# Slower: by a quarter and by enough to matter. Both are put on the same footing by how fast the computer was at the time.
function Compare-Speed($old, $new) {
    if (-not $old.Count -or -not $new.Count) { return }
    $scale = $old['stick'] / $new['stick']
    foreach ($k in $new.Keys | Sort-Object) {
        if ($k -eq 'stick') { continue }
        $a = 0.0; if ($old.ContainsKey($k)) { $a = $old[$k] }
        $b = $new[$k] * $scale
        $least = if ($k -match '\.worst$') { 1.5 } elseif ($k -match '^page') { 1.0 } elseif ($k -match '99%') { 0.4 } else { 0.08 }
        if ($b - $a -gt $least -and $b -gt $a * 1.25) { [pscustomobject]@{ what = $k; before = [Math]::Round($a, 2); now = [Math]::Round($b, 2) } }
    }
}

& $git -C $repo fetch -q origin
$new = & $git -C $repo rev-parse $Commit
if ($Against) { $old = & $git -C $repo rev-parse $Against }
else {
    # The newest one already measured that this commit grew from.
    $seen = @{}; if (Test-Path $csv) { Import-Csv $csv | ForEach-Object { $seen[$_.commit] = 1 } }
    $old = & $git -C $repo rev-list $new | Where-Object { $_ -ne $new -and $seen[$_] } | Select-Object -First 1
}
$h = Measure-Commit $new
"$(& $git -C $repo log -1 --format='%h %s' $new)"
foreach ($p in 'menu', 'parking', 'drive') { if ($h.ContainsKey("$p.mean")) { "  {0,-8} usual {1:0.00}  99% under {2:0.00}  worst {3:0.00} ms" -f $p, $h["$p.mean"], $h["$p.99%"], $h["$p.worst"] } }
"  pages    " + (($h.Keys | Where-Object { $_ -match '^page' } | Sort-Object | ForEach-Object { "$($_.Substring(5)) $($h[$_].ToString('0.0'))" }) -join ', ') + ' ms to open'
if (-not $old) { 'Nothing to compare it with yet.'; exit 0 }
$was = Measure-Commit $old
$slow = @(Compare-Speed $was $h)
"Compared with $(& $git -C $repo log -1 --format='%h %s' $old)"
if (-not $slow.Count) { '  Nothing got slower.'; exit 0 }
$slow | ForEach-Object { "  SLOWER {0}: {1:0.00} to {2:0.00} ms" -f $_.what, $_.before, $_.now }
if (-not $Blame) { '  Run it with -Blame to find the commit.'; exit 1 }

# The one that rose most, halved down.
$top = ($slow | Sort-Object { $_.now - $_.before } -Descending | Select-Object -First 1).what
$list = @(& $git -C $repo rev-list --reverse --first-parent "$old..$new" -- game)
if ($list -notcontains $new) { $list += $new }
$lo = -1; $hi = $list.Count - 1                 # lo: still quick, hi: slow
while ($hi - $lo -gt 1) {
    $mid = [int][Math]::Floor(($lo + $hi) / 2)
    $m = Measure-Commit $list[$mid]
    if (@(Compare-Speed $was $m | Where-Object { $_.what -eq $top }).Count) { $hi = $mid } else { $lo = $mid }
}
"  $top got slower in $(& $git -C $repo log -1 --format='%h %an: %s' $list[$hi])"
exit 1
