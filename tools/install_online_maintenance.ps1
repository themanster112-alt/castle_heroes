# Runs under the current user's interactive session; stores no password or key.
$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot 'run_online_maintenance.ps1'
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -WindowStyle Hidden -File "' + $runner + '"') -WorkingDirectory (Split-Path -Parent $PSScriptRoot)
$trigger = New-ScheduledTaskTrigger -Daily -At '04:00'
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 15) -MultipleInstances IgnoreNew
$principal = New-ScheduledTaskPrincipal -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName 'CastleHeros-DailyRoomCleanup' -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Description 'Delete only expired Castle Heros rooms after a 24-hour grace period.' -Force | Select-Object TaskName, State
Get-ScheduledTaskInfo -TaskName 'CastleHeros-DailyRoomCleanup' | Select-Object NextRunTime, LastTaskResult
$healthAction = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -WindowStyle Hidden -File "' + (Join-Path $PSScriptRoot 'run_online_health.ps1') + '"') -WorkingDirectory (Split-Path -Parent $PSScriptRoot)
$healthTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 15)
Register-ScheduledTask -TaskName 'CastleHeros-WebsiteHealth' -Action $healthAction -Trigger $healthTrigger -Settings $settings -Principal $principal -Description 'Check public game resources every 15 minutes; results in .dart_tool/maintenance/health.json.' -Force | Select-Object TaskName, State
