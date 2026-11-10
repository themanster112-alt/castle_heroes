$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $projectRoot
$logDirectory = Join-Path $projectRoot '.dart_tool/maintenance'
New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
$logPath = Join-Path $logDirectory ((Get-Date -Format 'yyyy-MM-dd') + '.log')
"Started: $(Get-Date -Format o)" | Out-File -LiteralPath $logPath -Append -Encoding utf8
& node (Join-Path $PSScriptRoot 'cleanup_online_rooms.cjs') --apply 2>&1 | Out-File -LiteralPath $logPath -Append -Encoding utf8
$cleanupExit = $LASTEXITCODE
"Finished: $(Get-Date -Format o); exit=$cleanupExit" | Out-File -LiteralPath $logPath -Append -Encoding utf8
if ($cleanupExit -ne 0) { exit $cleanupExit }
exit 0
