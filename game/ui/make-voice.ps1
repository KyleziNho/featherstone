# Makes a sound file of each line the game says, with Windows' own voice. Play.bat runs it before the game starts.
# The files stay on this computer (%APPDATA%\Godot\app_userdata\Featherstone Drive\voice). Never put them in the repository.
# Nothing changed: it ends in under a second. It never holds the game up for more than -Seconds: the next start carries on,
# and until then Windows' voice speaks the rest. It makes nothing while the game is running or the file given as -Flag exists.
param([string]$Engine = '', [int]$Seconds = 30, [string]$Flag = '')
$ErrorActionPreference = 'Stop'
$clock = [Diagnostics.Stopwatch]::StartNew()
trap { ' The voice files could not be made. Windows speaks instead.'; if ($Flag) { "$_" }; exit 0 }
$game = Split-Path $PSScriptRoot
$dir = Join-Path $env:APPDATA 'Godot\app_userdata\Featherstone Drive\voice'
[void][IO.Directory]::CreateDirectory($dir)

# What the lines come from. If none of it changed since a finished run, there is nothing to do.
function Get-Stamp {
    $all = @()
    foreach ($p in 'coach', 'gearbox', 'player', 'setup', 'ui') { if (Test-Path "$game\$p") { $all += [IO.Directory]::GetFiles("$game\$p", '*.gd') } }
    $all += [IO.Directory]::GetFiles("$game\data", 'rio-*.json')
    $all += "$game\data\hotspots.json", "$(Split-Path $game)\data\hotspots.json", $PSCommandPath
    $say = foreach ($p in $all) { $i = New-Object IO.FileInfo $p; if ($i.Exists) { "$p $($i.Length) $($i.LastWriteTimeUtc.Ticks)" } }
    $say -join "`n"
}
# What was heard since, which voice, and how many files there are.
function Get-Rest {
    $say = foreach ($p in "$dir\heard.txt", "$dir\voice.txt") { if ([IO.File]::Exists($p)) { [IO.File]::ReadAllText($p) } else { 'none' } }
    ($say -join "`n") + "`nfiles " + [IO.Directory]::GetFiles($dir, '*.wav').Count
}
$stamp = Get-Stamp
$stampFile = "$dir\done.txt"; $listFile = "$dir\list-from.txt"
$listed = [IO.File]::Exists("$dir\lines.txt") -and [IO.File]::Exists($listFile) -and [IO.File]::ReadAllText($listFile) -eq $stamp
if ($listed -and [IO.File]::Exists($stampFile) -and [IO.File]::ReadAllText($stampFile) -eq (Get-Rest)) { exit 0 }

function Test-Busy {
    if ($Flag -and (Test-Path $Flag)) { return $true }
    [bool](Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" | Where-Object { $_.CommandLine -match '--log-file' })
}
if (Test-Busy) { exit 0 }
if ([IO.Directory]::GetFiles($dir, '*.wav').Count -lt 100) { ' Getting the voice ready, about 10 seconds, only this once.' } else { ' Getting new words ready for the voice.' }
if ($Engine -and -not $listed) {
    $p = Start-Process $Engine -ArgumentList "--headless --xr-mode off --path `"$game`" -s res://ui/voice_lines.gd" -PassThru -WindowStyle Hidden
    if (-not $p.WaitForExit(15000)) { $p.Kill(); throw 'the list took too long' }
    [IO.File]::WriteAllText($listFile, $stamp)
}
if (-not (Test-Path "$dir\lines.txt")) { throw 'no list' }

Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media, ContentType = WindowsRuntime]
$asTask = [WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asTask = $asTask.MakeGenericMethod([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
$voices = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
# The voice the game itself chose, if it has run before. Another voice would never be played: the name would not match.
if (Test-Path "$dir\voice.txt") { $id = [IO.File]::ReadAllText("$dir\voice.txt"); $voice = $voices | Where-Object { $_.Id -eq $id } | Select-Object -First 1 }
else { $voice = $voices | Where-Object { $_.Language -eq 'en-GB' } | Select-Object -First 1 }
if (-not $voice) { throw 'the voice of the game is not one Windows can save' }
[IO.File]::WriteAllText("$dir\voice.txt", $voice.Id)
$talk = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$talk.Voice = $voice
# The same three numbers the engine gives Windows for voice.gd's RATE and VOLUME, so a file sounds and is as loud as the voice itself.
$talk.Options.SpeakingRate = 1.05
$talk.Options.AudioPitch = 1.0
$talk.Options.AudioVolume = 0.8
$md5 = [Security.Cryptography.MD5]::Create()
$want = @{}; $made = 0; $left = 0; $busy = $false
$lines = [IO.File]::ReadAllLines("$dir\lines.txt")
if ([IO.File]::Exists("$dir\heard.txt")) { $lines += [IO.File]::ReadAllLines("$dir\heard.txt") }
foreach ($text in $lines) {
    if (-not $text) { continue }
    $name = -join ($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes("$($voice.Id)|1.05|80|$text")) | ForEach-Object { $_.ToString('x2') })
    $want["$name.wav"] = 1
    $file = "$dir\$name.wav"
    if (Test-Path $file) { continue }
    if (-not $busy) { $busy = ($clock.Elapsed.TotalSeconds -gt $Seconds - 3) -or ($Flag -and (Test-Path $Flag)) -or ($made % 50 -eq 49 -and (Test-Busy)) }
    if ($busy) { $left++; continue }
    $task = $asTask.Invoke($null, @($talk.SynthesizeTextToStreamAsync($text)))
    if (-not $task.Wait(3000)) { throw 'no sound from Windows' }
    $in = [IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($task.Result)
    $out = [IO.File]::Create("$file.part"); $in.CopyTo($out); $out.Close(); $in.Dispose(); $task.Result.Dispose()
    Move-Item -Force "$file.part" $file          # whole or not at all
    $made++
}
# Lines that are no longer said.
$old = @(Get-ChildItem $dir -Filter *.wav | Where-Object { -not $want.ContainsKey($_.Name) }); $old | Remove-Item -Force -Confirm:$false
if ($left -eq 0) { [IO.File]::WriteAllText($stampFile, (Get-Rest)) }
if ($Flag) { "made $made, still to make $left, removed $($old.Count), $([int]$clock.Elapsed.TotalSeconds) s" }
