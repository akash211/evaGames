# Registers (or updates) the scheduled task "EvaGames overnight art": daily at 02:00, wakes the PC, AC power only,
# only when the PC is idle (so it does not start while someone is using it), stops after 8 h 15 min at the latest (the script itself ends by 10:00).
# Remove it again with:  Unregister-ScheduledTask -TaskName 'EvaGames overnight art' -Confirm:$false
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$Here\overnight.ps1`"" -WorkingDirectory $Here
$trigger = New-ScheduledTaskTrigger -Daily -At 2:00am
# Battery: the defaults already mean "don't start on battery, stop if it goes on battery" (the switches that
# exist are the opposites, -AllowStartIfOnBatteries / -DontStopIfGoingOnBatteries, so they are left out).
# -DontStopOnIdleEnd: keep running if someone touches the PC; the temperature guard and the 10:00 stop still apply.
$settings = New-ScheduledTaskSettingsSet -WakeToRun -DontStopOnIdleEnd `
  -RunOnlyIfIdle -IdleDuration (New-TimeSpan -Minutes 10) -IdleWaitTimeout (New-TimeSpan -Hours 2) `
  -ExecutionTimeLimit (New-TimeSpan -Hours 8 -Minutes 15) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName 'EvaGames overnight art' -Action $action -Trigger $trigger -Settings $settings `
  -Description 'EvaGames: local GPU art generation from tools/localgen/queue.txt, 02:00-10:00' -Force | Out-Null
Get-ScheduledTask -TaskName 'EvaGames overnight art' | Select-Object TaskName, State
