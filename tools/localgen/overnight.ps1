# EvaGames overnight art on the local GPU (RTX 5050).
#   powershell -ExecutionPolicy Bypass -File tools\localgen\overnight.ps1            (exits at once outside 02:00-10:00)
#   powershell -ExecutionPolicy Bypass -File tools\localgen\overnight.ps1 -Force     (runs now, until the next -Until)
#   powershell -ExecutionPolicy Bypass -File tools\localgen\overnight.ps1 -DryRun    (plan + GPU reading + status.json, no generation)
# Processes the job files in tools/localgen/queue.txt by priority (lower number first), skipping images that already
# exist (resumable), writing into art-src/gen/<job name>/. Never starts an image that would end after -Until (10:00).
# Temperature guard: polls nvidia-smi every 30 s; at >= 85 C or thermal throttling it pauses after the current image
# until the GPU is at <= 72 C. Every pause is logged. Logs: art-src/gen/_overnight_logs/; live status:
# art-src/gen/_overnight_logs/status.json.
param(
  [switch]$Force,
  [string]$Until = '10:00',
  [string]$From = '02:00',
  [switch]$DryRun,
  [double]$HotC = 85,
  [double]$CoolC = 72,
  [int]$PollSeconds = 30,
  [string]$Only = '',   # comma-separated job names (e.g. 26_models_starter): run just these
  [switch]$WaitForWindow,   # started early (e.g. in the evening): keep the PC awake and wait for the window
  [switch]$SelfTest   # runs the temperature guard against made-up readings, then exits
)
$ErrorActionPreference = 'Continue'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path

# ---- keep the PC awake, first thing ------------------------------------------------------------------------------
# This laptop uses Modern Standby: when the screen turns off it can go into standby even with sleep set to "Never",
# and a wake timer only gives a second or two before it goes back. So the very first thing is to hold the system AND
# the display awake (ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED | ES_AWAYMODE_REQUIRED) for as long as
# this script runs. The helper is compiled once into tools/localgen/.cache (Add-Type would otherwise run the C#
# compiler, ~20 s). Windows drops the request by itself when this process exits.
$PowerDll = Join-Path $Here '.cache\EvaPower.dll'
if (-not ('Eva.Power' -as [type])) {
  if (Test-Path $PowerDll) { Add-Type -Path $PowerDll }
  else {
    New-Item -ItemType Directory -Force (Split-Path $PowerDll) | Out-Null
    Add-Type -Namespace Eva -Name Power -OutputAssembly $PowerDll -OutputType Library `
      -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
    Add-Type -Path $PowerDll
  }
}
$EsContinuous = [uint32]2147483648  # ES_CONTINUOUS; 0x80000000 would be a negative Int32 in PowerShell
$EsAwake = $EsContinuous + 1 + 2 + 64  # + SYSTEM_REQUIRED + DISPLAY_REQUIRED + AWAYMODE_REQUIRED
if (-not $DryRun -and -not $SelfTest) { [void][Eva.Power]::SetThreadExecutionState($EsAwake) }
$Repo = (Resolve-Path (Join-Path $Here '..\..')).Path
# Task Scheduler may start us with a thinner PATH: find uv by name, else at its known install places.
$Uv = (Get-Command uv -ErrorAction SilentlyContinue).Source
if (-not $Uv) {
  $Uv = @("$env:LOCALAPPDATA\Microsoft\WinGet\Links\uv.exe", "$env:USERPROFILE\.local\bin\uv.exe", "$env:USERPROFILE\.cargo\bin\uv.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $Uv) { $Uv = 'uv' }
$LogDir = Join-Path $Repo 'art-src\gen\_overnight_logs'
New-Item -ItemType Directory -Force $LogDir | Out-Null
$Stamp = '{0:yyyy-MM-dd_HHmm}' -f (Get-Date)
$Log = Join-Path $LogDir "$Stamp.log"
$StatusFile = Join-Path $LogDir 'status.json'
$PauseFile = Join-Path $LogDir 'pause.flag'
$ProgressFile = Join-Path $LogDir 'progress.json'
function Write-Log($m) { '{0:HH:mm:ss} {1}' -f (Get-Date), $m | Tee-Object -FilePath $Log -Append }

function Get-TodayAt([string]$hhmm) {
  $h, $m = $hhmm.Split(':') | ForEach-Object { [int]$_ }
  (Get-Date).Date.AddHours($h).AddMinutes($m)
}
$now = Get-Date
$winStart = Get-TodayAt $From
$winEnd = Get-TodayAt $Until
$inWindow = ($now -ge $winStart) -and ($now -lt $winEnd)
if (-not $inWindow -and $WaitForWindow -and -not $Force -and -not $DryRun -and -not $SelfTest -and $now -lt $winStart.AddDays(1)) {
  # started in the evening: keep the PC awake (requested above) and wait for the window, so a 02:00 wake timer
  # never has to race Modern Standby
  $start = if ($now -lt $winStart) { $winStart } else { $winStart.AddDays(1) }
  Write-Host "Waiting until $($start.ToString('ddd HH:mm')) with the PC kept awake."
  while ((Get-Date) -lt $start) { Start-Sleep -Seconds 60 }
  $now = Get-Date; $winStart = Get-TodayAt $From; $winEnd = Get-TodayAt $Until
  $inWindow = $true
}
if (-not $inWindow -and -not $Force -and -not $DryRun -and -not $SelfTest) {
  Write-Host "Outside the $From-$Until window: not starting (use -Force to run anyway)."
  [void][Eva.Power]::SetThreadExecutionState($EsContinuous)
  exit 0
}
$deadline = if ($now -lt $winEnd) { $winEnd } else { $winEnd.AddDays(1) }  # the next -Until

# one runner at a time (the scheduled task and a manual start could overlap)
$mutex = New-Object System.Threading.Mutex($false, 'Global\EvaGamesOvernightArt')
if (-not $mutex.WaitOne(0)) { Write-Host 'Another overnight run is active: not starting.'; exit 0 }

# ---- GPU readings -------------------------------------------------------------------------------------------------
$script:ReasonField = 'clocks_throttle_reasons.active'
function Get-Gpu {
  $raw = & nvidia-smi "--query-gpu=temperature.gpu,power.draw,$script:ReasonField" --format=csv,noheader,nounits 2>$null
  if (-not $raw -or "$raw" -match 'Invalid|not a valid') {
    $script:ReasonField = 'clocks_event_reasons.active'  # newer drivers' name for the same field
    $raw = & nvidia-smi "--query-gpu=temperature.gpu,power.draw,$script:ReasonField" --format=csv,noheader,nounits 2>$null
  }
  if (-not $raw) { return $null }
  $f = ("$raw" -split ',') | ForEach-Object { $_.Trim() }
  $t = 0.0; $p = 0.0; $bits = [uint64]0
  [void][double]::TryParse($f[0], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$t)
  [void][double]::TryParse($f[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$p)
  if ($f[2] -match '^0x([0-9a-fA-F]+)$') { $bits = [Convert]::ToUInt64($Matches[1], 16) }
  # 0x20 = SW thermal slowdown, 0x40 = HW thermal slowdown
  [pscustomobject]@{ TempC = $t; PowerW = $p; Reasons = $f[2]; Thermal = (($bits -band 0x60) -ne 0) }
}

# ---- status.json ---------------------------------------------------------------------------------------------------
$script:S = [ordered]@{
  updated = $null; state = 'starting'; deadline = $deadline.ToString('s'); current_job = $null; current_image = $null
  images_done = 0; images_remaining = 0; last_temp_c = $null; power_w = $null; thermal_throttle = $false
  paused = $false; pauses = 0; last_error = $null; eta = $null; eta_note = $null; log = $Log
}
$script:SecPerImage = 210.0
function Save-Status {
  $script:S.updated = (Get-Date).ToString('s')
  $rem = [int]$script:S.images_remaining
  if ($rem -gt 0) {
    # spread over nights: what does not fit before the deadline continues in the next 02:00-10:00 windows
    $need = $rem * $script:SecPerImage
    $avail = [math]::Max(0, ($deadline - (Get-Date)).TotalSeconds)
    if ($need -le $avail) {
      $eta = (Get-Date).AddSeconds($need)
      $script:S.eta_note = 'queue finishes before the deadline'
    } else {
      $nightS = ($winEnd - $winStart).TotalSeconds
      $left = $need - $avail
      $n = [math]::Ceiling($left / $nightS)
      $eta = $deadline.Date.AddDays($n).Add($winStart.TimeOfDay).AddSeconds($left - ($n - 1) * $nightS)
      $fit = [math]::Floor($avail / $script:SecPerImage)
      $script:S.eta_note = "about $fit more before $($deadline.ToString('HH:mm')); the rest needs $n more night(s)"
    }
    $script:S.eta = $eta.ToString('s')
  } else { $script:S.eta = $null; $script:S.eta_note = 'nothing left' }
  $tmp = "$StatusFile.tmp"
  [IO.File]::WriteAllText($tmp, ($script:S | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))  # no BOM
  Move-Item -Force $tmp $StatusFile
}

$script:Paused = $false
$script:PausedAt = $null
$script:LastTempLog = [datetime]::MinValue
function Watch-Gpu {
  $g = Get-Gpu
  if (-not $g) { return }
  $script:S.last_temp_c = $g.TempC; $script:S.power_w = $g.PowerW; $script:S.thermal_throttle = $g.Thermal
  if (((Get-Date) - $script:LastTempLog).TotalMinutes -ge 10) {
    Write-Log ("gpu {0:N0} C, {1:N0} W, reasons {2}" -f $g.TempC, $g.PowerW, $g.Reasons); $script:LastTempLog = Get-Date
  }
  if (-not $script:Paused -and ($g.TempC -ge $HotC -or $g.Thermal)) {
    $why = if ($g.Thermal) { "thermal throttling ($($g.Reasons))" } else { "$($g.TempC) C >= $HotC C" }
    New-Item -ItemType File -Force $PauseFile | Out-Null
    $script:Paused = $true; $script:PausedAt = Get-Date; $script:S.pauses++
    Write-Log "PAUSE: $why; pausing after the current image until <= $CoolC C"
  } elseif ($script:Paused -and $g.TempC -le $CoolC) {
    Remove-Item -Force $PauseFile -ErrorAction SilentlyContinue
    $mins = ((Get-Date) - $script:PausedAt).TotalMinutes
    Write-Log ("RESUME: {0} C after {1:N1} min" -f $g.TempC, $mins)
    $script:Paused = $false
  }
  $script:S.paused = $script:Paused
}

if ($SelfTest) {
  $script:Fake = [System.Collections.Queue]::new()
  foreach ($r in @(@(60, 0), @(86, 0), @(80, 0), @(73, 0), @(72, 0), @(70, 0x40), @(71, 0), @(60, 0))) { $script:Fake.Enqueue($r) }
  function Get-Gpu { $r = $script:Fake.Dequeue(); [pscustomobject]@{ TempC = $r[0]; PowerW = 50; Reasons = ('0x{0:x}' -f $r[1]); Thermal = (($r[1] -band 0x60) -ne 0) } }
  $Log = Join-Path $env:TEMP 'evagames_overnight_selftest.log'
  while ($script:Fake.Count) { Watch-Gpu; Write-Host ("  {0,3} C thermal {1,-5} -> paused {2}, flag {3}" -f $script:S.last_temp_c, $script:S.thermal_throttle, $script:S.paused, (Test-Path $PauseFile)) }
  Remove-Item -Force $PauseFile -ErrorAction SilentlyContinue
  $mutex.ReleaseMutex(); exit 0
}

# ---- start ---------------------------------------------------------------------------------------------------------
$RunStart = Get-Date
Remove-Item -Force $PauseFile, $ProgressFile -ErrorAction SilentlyContinue

try {
  # don't start if someone is using the GPU (a game, a video editor, another model)
  $smi = & nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader,nounits 2>$null
  if ($smi -and -not $DryRun) {
    $u, $mem = ("$smi" -split ',') | ForEach-Object { [int]$_.Trim() }
    if ($u -gt 25 -or $mem -gt 2500) {
      Write-Log "GPU busy (util $u%, $mem MiB used): not starting"
      $script:S.state = 'not-started (GPU busy)'; Save-Status; exit 0
    }
  }

  Push-Location $Here
  $planJson = & $Uv run python queue_plan.py --json 2>$null
  Pop-Location
  $plan = ("$planJson" | ConvertFrom-Json)
  $jobs = @($plan.jobs | Where-Object { $_.remaining -gt 0 })
  if ($Only) { $want = $Only.Split(',') | ForEach-Object { $_.Trim() }; $jobs = @($jobs | Where-Object { $want -contains $_.name }) }
  $script:S.images_remaining = [int]$plan.remaining
  Write-Log ("start{0}: {1} job files with work, {2} images to make, deadline {3:yyyy-MM-dd HH:mm}" -f `
      ($(if ($Force -and -not $inWindow) { ' (forced)' } else { '' })), $jobs.Count, $plan.remaining, $deadline)
  foreach ($j in $jobs) { Write-Log ("  prio {0,3}  {1,-24} {2,4} images" -f $j.priority, $j.name, $j.remaining) }
  Watch-Gpu
  if ($DryRun) {
    $script:S.state = 'dry-run'; Save-Status
    Write-Log "dry run: gpu $($script:S.last_temp_c) C, thermal $($script:S.thermal_throttle); status -> $StatusFile"
    exit 0
  }

  $jobList = [System.Collections.ArrayList]@($jobs); $retried = @{}
  for ($ji = 0; $ji -lt $jobList.Count; $ji++) {
    $j = $jobList[$ji]
    if ((Get-Date).AddSeconds($script:SecPerImage) -ge $deadline) { Write-Log 'deadline reached'; $script:S.state = 'deadline'; break }
    $out = Join-Path $Repo "art-src\gen\$($j.name)"
    $jobOut = Join-Path $LogDir "${Stamp}_$($j.name).out.log"
    $jobErr = Join-Path $LogDir "${Stamp}_$($j.name).err.log"
    $script:S.current_job = $j.name; $script:S.state = 'loading'; Save-Status
    Write-Log "job $($j.file) -> $out ($($j.remaining) images)"
    $argList = @('run', 'python', 'edit_local.py', '--job', "`"$(Join-Path $Repo $j.file)`"", '--out-dir', "`"$out`"",
      '--deadline', $deadline.ToString('s'), '--pause-file', "`"$PauseFile`"", '--progress-file', "`"$ProgressFile`"")
    $proc = Start-Process -FilePath $Uv -ArgumentList $argList -WorkingDirectory $Here -NoNewWindow -PassThru `
      -RedirectStandardOutput $jobOut -RedirectStandardError $jobErr
    $null = $proc.Handle  # keeps ExitCode readable after exit
    $p = $null
    $doneBefore = [int]$script:S.images_done
    $remBefore = [int]$script:S.images_remaining
    $lastTick = Get-Date
    while (-not $proc.HasExited) {
      # a long gap between polls means the laptop was in standby (lid closed / power button): say so in the log
      $gap = ((Get-Date) - $lastTick).TotalSeconds
      if ($gap -gt 3 * $PollSeconds + 30) {
        Write-Log ("STANDBY: the PC was asleep for about {0:N0} min (from {1:HH:mm}); nothing ran meanwhile" -f ($gap / 60), $lastTick)
      }
      $lastTick = Get-Date
      # the generator stops itself before the deadline, but it cannot while it is still loading the model
      # (e.g. after a standby): never let GPU work run past the window
      if ((Get-Date) -ge $deadline) {
        Write-Log 'deadline passed while the job was running: stopping it'
        & taskkill /PID $proc.Id /T /F 2>$null | Out-Null
        $script:S.state = 'deadline'
        break
      }
      Watch-Gpu
      if (Test-Path $ProgressFile) {
        try {
          $p = Get-Content -Raw $ProgressFile | ConvertFrom-Json
          if ($p.job -eq $j.name) {
            $script:S.images_done = $doneBefore + [int]$p.done
            $script:S.images_remaining = $remBefore - [int]$p.done
            $script:S.current_image = $p.current
            $script:S.state = if ($script:Paused -or $p.phase -eq 'paused') { 'paused' } else { "$($p.phase)" }
            # ETA from this run's real pace (model loads included), not from one job's average
            $doneNow = [int]$script:S.images_done
            if ($doneNow -ge 5) { $script:SecPerImage = ((Get-Date) - $RunStart).TotalSeconds / $doneNow }
          }
        } catch { }
      }
      Save-Status
      [void]$proc.WaitForExit($PollSeconds * 1000)
    }
    $code = $proc.ExitCode
    if (Test-Path $ProgressFile) {
      try { $p = Get-Content -Raw $ProgressFile | ConvertFrom-Json
        if ($p.job -eq $j.name) { $script:S.images_done = $doneBefore + [int]$p.done; $script:S.images_remaining = $remBefore - [int]$p.done }
      } catch { }
    }
    if ($code -ne 0 -and $script:S.state -ne 'deadline') {
      $err = Get-Content $jobErr -ErrorAction SilentlyContinue | Where-Object { $_ -match 'Error|Exception|failed' } | Select-Object -Last 1
      $script:S.last_error = "$($j.name): exit $code $(if ($err) { "- $err" })"
      Write-Log "job $($j.name) FAILED (exit $code): $err  (see $jobErr)"
      # GPU out of memory (e.g. another process still held VRAM): wait, then try the job once more
      $oom = Select-String -Path $jobErr -Pattern 'out of memory' -Quiet -ErrorAction SilentlyContinue
      if ($oom -and -not $retried[$j.name]) {
        $retried[$j.name] = $true
        Write-Log "out of GPU memory: retrying $($j.name) once in 2 minutes"
        Start-Sleep -Seconds 120
        [void]$jobList.Insert($ji + 1, $j)
      }
    } else { Write-Log "job $($j.name) finished" }
    Save-Status
    if ($p -and $p.phase -eq 'deadline') { Write-Log 'deadline reached'; $script:S.state = 'deadline'; break }
  }
  if ($script:S.state -ne 'deadline') { $script:S.state = 'finished' }
  $script:S.current_job = $null; $script:S.current_image = $null
  Write-Log "done: $($script:S.images_done) images this run, $($script:S.images_remaining) left, $($script:S.pauses) cooling pauses"
} finally {
  Remove-Item -Force $PauseFile -ErrorAction SilentlyContinue
  $script:S.paused = $false
  Save-Status
  [void][Eva.Power]::SetThreadExecutionState($EsContinuous)
  $mutex.ReleaseMutex()
}
