# The phone frame-rate test, start to end, with nobody at the phone (beyond approving an install
# the first time): builds the APK (unless -NoBuild), installs it over adb, waits for the phone to
# be cool, starts the game's self-running battle royale (PhoneBench, client/game/phone_bench.gd),
# waits for "[bench] done", and saves and summarises the [perf] lines.
#
#   powershell -ExecutionPolicy Bypass -File tools/phone_bench.ps1 [-Fighters 15] [-Seconds 60] [-Arena rooftops] [-NoBuild] [-Out <log>]
#
# The phone: wireless debugging on (adb pairs over mDNS) or a cable. -Device picks one by serial.
param(
	[int]$Fighters = 15,
	[int]$Seconds = 60,
	[string]$Arena = "rooftops",
	[switch]$NoBuild,
	[string]$Out = "",
	[string]$Device = "",
	[int]$MaxTempTenths = 380
)
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$pkg = "com.artificialinteractive.rangbazi"
$activity = "$pkg/com.godot.game.GodotAppLauncher"
$godot = if ($env:GODOT) { $env:GODOT } else { "$env:LOCALAPPDATA\Programs\Godot-4.7.2-standard\Godot_v4.7.2-stable_win64_console.exe" }
$apk = Join-Path $repo "build\android\rangbaazi.apk"
if ($Out -eq "") { $Out = Join-Path $env:TEMP ("phone_bench_{0:yyyyMMdd_HHmmss}.log" -f (Get-Date)) }

# A plain function (no param block), so adb's own -d, -c, -S... never bind to PowerShell's -Debug and the like.
function Invoke-Adb { if ($script:Device) { & adb -s $script:Device @args } else { & adb @args } }

# The APK export stops adb's server, and a wireless phone takes a few seconds to come back.
function Wait-Phone {
	cmd /c "adb start-server >nul 2>&1" # through cmd: adb's "daemon started" on stderr would stop this script
	for ($i = 0; $i -lt 20; $i++) {
		# A phone given as address:port is not always announced on the network, so connect to it.
		if ($script:Device -match "^[\d.]+:\d+$") { cmd /c "adb connect $script:Device >nul 2>&1" }
		$list = @(adb devices | Select-String "\tdevice$" | ForEach-Object { ($_ -split "\t")[0] })
		if ($script:Device -and $list -contains $script:Device) { return }
		if (-not $script:Device -and $list.Count -ge 1) { $script:Device = $list[0]; return }
		Start-Sleep 2
	}
	throw "No phone found over adb (is wireless debugging on?)"
}
Wait-Phone
Write-Host "phone: $Device"

# Behind the lock screen the game is paused and an install cannot be approved: stop before starting.
function Assert-Unlocked {
	if ((Invoke-Adb shell "dumpsys window") -match "isKeyguardShowing=true") { throw "The phone is locked: unlock it, then run this again" }
}

if (-not $NoBuild) {
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = "$env:APPDATA\Godot\keystores\debug.keystore"
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = "androiddebugkey"
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = "android"
	& $godot --headless --path (Join-Path $repo "client") --export-release Android ../build/android/rangbaazi.apk *> (Join-Path $env:TEMP "phone_bench_export.log")
	if ($LASTEXITCODE -ne 0) { throw "APK export failed (see $env:TEMP\phone_bench_export.log)" }
	Wait-Phone
	Assert-Unlocked
	Invoke-Adb install -r $apk
	if ($LASTEXITCODE -ne 0) { throw "install failed" }
}

# A warm phone throttles: wait (up to 5 min) for the battery to cool below MaxTempTenths.
for ($i = 0; $i -lt 30; $i++) {
	$t = [int]((Invoke-Adb shell "cat /sys/class/power_supply/battery/temp") -join "").Trim()
	if ($t -le $MaxTempTenths) { break }
	Write-Host ("phone at {0:N1} C, cooling..." -f ($t / 10.0))
	Invoke-Adb shell am force-stop $pkg | Out-Null
	Start-Sleep 10
}
$cap = ((Invoke-Adb shell "cat /sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq") -join "").Trim()
$charging = (Invoke-Adb shell "dumpsys battery") -match "powered: true"
Write-Host ("before: battery {0:N1} C, big-core cap {1} MHz, charging: {2}" -f ($t / 10.0), ([int]$cap / 1000), [bool]$charging)

Assert-Unlocked
Invoke-Adb shell svc power stayon true | Out-Null
Invoke-Adb shell input keyevent KEYCODE_WAKEUP | Out-Null
$trigger = Join-Path $env:TEMP "bench.txt"
Set-Content -NoNewline -Encoding ascii $trigger "$Fighters,$Seconds,$Arena"
Invoke-Adb shell mkdir -p "/sdcard/Android/data/$pkg/files" | Out-Null
Invoke-Adb push $trigger "/sdcard/Android/data/$pkg/files/bench.txt" | Out-Null
Invoke-Adb logcat -c
Invoke-Adb logcat -G 16M 2>$null | Out-Null
Invoke-Adb shell am start -S -n $activity | Out-Null

# Collect as it runs (the log buffer rotates), until "[bench] done" or the time runs out.
$lines = New-Object System.Collections.Generic.List[string]
$deadline = (Get-Date).AddSeconds($Seconds + 60)
$done = $false
while ((Get-Date) -lt $deadline -and -not $done) {
	Start-Sleep 5
	# The clocks as it runs (the game may not read them itself): a slow stretch with low ones is the
	# phone throttling, not the game. And the engine's own errors, which cost time and were never seen.
	$clocks = (Invoke-Adb shell "cat /sys/class/power_supply/battery/temp /sys/devices/system/cpu/cpu7/cpufreq/scaling_max_freq /sys/devices/system/cpu/cpu7/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu4/cpufreq/scaling_cur_freq") -join " "
	$now = @(Invoke-Adb logcat -d -v brief | Where-Object { $_ -match "godot\s*\(?.*\[(perf|bench)\]" -or $_ -match "^[EW]/godot" })
	$n = $clocks -split "\s+"
	if ($n.Count -ge 4) { $now += ("clocks: battery {0:N1} C, cpu7 cap {1} now {2} MHz, cpu4 now {3} MHz" -f ([int]$n[0] / 10.0), ([int]$n[1] / 1000), ([int]$n[2] / 1000), ([int]$n[3] / 1000)) }
	Invoke-Adb logcat -c
	foreach ($l in $now) { $lines.Add($l); if ($l -match "\[bench\] done") { $done = $true } }
}
Invoke-Adb shell svc power stayon false | Out-Null
$lines | Set-Content -Encoding utf8 $Out
$t2 = [int]((Invoke-Adb shell "cat /sys/class/power_supply/battery/temp") -join "").Trim()
Write-Host ("after: battery {0:N1} C; log: {1}" -f ($t2 / 10.0), $Out)
if (-not $done) { Write-Host "WARNING: no '[bench] done' seen (did the game start the bench?)" }

# Summary: join each [perf] line with its "[perf] + " pieces, then one row per 5 s.
$errors = 0
$at = -1 # the last [perf] line's place in $joined (a clocks line may come between it and its pieces)
$joined = New-Object System.Collections.Generic.List[string]
foreach ($l in $lines) {
	if ($l -match "^clocks: ") { $joined.Add($l); continue }
	if ($l -notmatch "\[(perf|bench)\]") { $errors++; continue }
	$body = ($l -replace "^.*?: ", "")
	if ($body -match "^\[perf\] \+ (.*)$") { if ($at -ge 0) { $joined[$at] += " " + $matches[1] } }
	else { $joined.Add($body); $at = $joined.Count - 1 }
}
if ($errors) { Write-Host "$errors engine error or warning lines are in the log" }
function Get-Num($pattern, $text) { if ($text -match $pattern) { $matches[1] } else { "-" } }
foreach ($j in $joined) {
	if ($j -match "^\[bench\]|^clocks: ") { Write-Host $j; continue }
	Write-Host ("{0,5} fps  slowest {1,5}  arena {2,5}  step {3,4}  draw calls {4,4}  fighters {5} tags {6} hud {7}  flush {8} render {9}  alive {10}  physics {11} nodes {12} touch {13} whites {14} untimed {15} plans {16}" -f `
		(Get-Num "\(([\d.]+) fps\)" $j), (Get-Num "slowest ([\d.]+)" $j), (Get-Num "arena drawing ([\d.]+)" $j), (Get-Num "match step ([\d.]+)" $j),
		(Get-Num "(\d+) draw calls" $j), (Get-Num "fighters ([\d.]+)" $j), (Get-Num "markers ([\d.]+)" $j), (Get-Num "hud ([\d.]+)" $j),
		(Get-Num "flush ms ([\d.]+)" $j), (Get-Num "render ms ([\d.]+)" $j), (Get-Num "alive ([\d.]+)" $j),
		(Get-Num "physics ms ([\d.]+)" $j), (Get-Num "nodes ms ([\d.]+)" $j), (Get-Num "touch ms ([\d.]+)" $j),
		(Get-Num "hit whites ([\d.]+)" $j), (Get-Num "untimed ms ([\d.]+)" $j), (Get-Num "plans ahead ([\d.]+)" $j))
}
