# Daytime/extended art runs (Akash allows GPU use when he is not using the laptop): runs overnight.ps1 -Force again
# and again until -Until, so job files added to queue.txt while it runs (e.g. turnaround views written after the
# fronts are picked) are picked up on the next pass. Each pass keeps overnight.ps1's guards: temperature pause,
# deadline, and the single-instance mutex (the 02:00 task cannot start a second copy).
# Start it detached, never as a child of a Claude session:
#   Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine='powershell.exe -NoProfile
#     -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Projects\evaGames\tools\localgen\keep_running.ps1"
#     -Until "2026-12-15 10:00"'; CurrentDirectory='C:\Projects\evaGames'}
param(
  [Parameter(Mandatory = $true)][string]$Until,   # e.g. "2026-12-15 10:00"
  [int]$IdleMinutes = 10                            # wait between passes when the queue is empty
)
$ErrorActionPreference = 'Continue'
$deadline = [datetime]::Parse($Until)
$runner = Join-Path $PSScriptRoot 'overnight.ps1'
$log = Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'art-src\gen\_overnight_logs\keep_running.log'
function Note($m) { Add-Content -Path $log -Value ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $m) }
Note "start, until $deadline"
while ((Get-Date) -lt $deadline) {
  $t0 = Get-Date
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner -Force -Until $deadline.ToString('HH:mm')
  $mins = ((Get-Date) - $t0).TotalMinutes
  Note ("pass ended after {0:N0} min" -f $mins)
  if ($mins -lt 5) { Start-Sleep -Seconds ($IdleMinutes * 60) }   # nothing to do (or another run active): wait
}
Note 'deadline reached'
