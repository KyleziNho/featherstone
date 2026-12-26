# Makes a sound file of each line the game says, with Windows' own voice. Play.bat runs it before the game starts.
# The files stay on this computer (%APPDATA%\Godot\app_userdata\Featherstone Drive\voice). Never put them in the repository.
# It stops by itself when the game is running, when the file given as -Flag exists, or after -Seconds; the next start carries on.
param([int]$Seconds = 90, [string]$Flag = '')
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:APPDATA 'Godot\app_userdata\Featherstone Drive\voice'
if (-not (Test-Path "$dir\lines.txt")) { 'no list'; exit 0 }
function Test-Busy {
    if ($Flag -and (Test-Path $Flag)) { return $true }
    [bool](Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" | Where-Object { $_.CommandLine -match '--log-file' })
}
if (Test-Busy) { 'the game is running: nothing made'; exit 0 }
$me = Get-Process -Id $PID; $me.PriorityClass = 'BelowNormal'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media, ContentType = WindowsRuntime]
$asTask = [WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asTask = $asTask.MakeGenericMethod([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
$all = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices
# The voice the game itself chose, if it has run before. Another voice would never be played: the name would not match.
$voice = $null
if (Test-Path "$dir\voice.txt") { $id = [IO.File]::ReadAllText("$dir\voice.txt"); $voice = $all | Where-Object { $_.Id -eq $id } | Select-Object -First 1 }
else { $voice = $all | Where-Object { $_.Language -eq 'en-GB' } | Select-Object -First 1 }
if (-not $voice) { 'the voice of the game is not one Windows can save'; exit 0 }
$talk = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$talk.Voice = $voice
$talk.Options.SpeakingRate = 1.05
$talk.Options.AudioPitch = 1.0
$talk.Options.AudioVolume = 0.8
$md5 = [Security.Cryptography.MD5]::Create()
$want = @{}; $made = 0; $left = 0; $clock = [Diagnostics.Stopwatch]::StartNew(); $busy = $false
foreach ($text in [IO.File]::ReadAllLines("$dir\lines.txt")) {
    if (-not $text) { continue }
    $name = -join ($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes("$($voice.Id)|1.05|80|$text")) | ForEach-Object { $_.ToString('x2') })
    $want["$name.wav"] = 1
    $file = "$dir\$name.wav"
    if (Test-Path $file) { continue }
    if (-not $busy) { $busy = ($clock.Elapsed.TotalSeconds -gt $Seconds) -or ($Flag -and (Test-Path $Flag)) -or ($made % 10 -eq 9 -and (Test-Busy)) }
    if ($busy) { $left++; continue }
    $task = $asTask.Invoke($null, @($talk.SynthesizeTextToStreamAsync($text)))
    $task.Wait()
    $in = [IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($task.Result)
    $out = [IO.File]::Create("$file.part"); $in.CopyTo($out); $out.Close(); $in.Dispose(); $task.Result.Dispose()
    Move-Item -Force "$file.part" $file          # whole or not at all
    $made++
}
# Lines that are no longer said.
$old = @(Get-ChildItem $dir -Filter *.wav | Where-Object { -not $want.ContainsKey($_.Name) }); $old | Remove-Item -Force -Confirm:$false
"made $made, still to make $left, removed $($old.Count), $([int]$clock.Elapsed.TotalSeconds) s"