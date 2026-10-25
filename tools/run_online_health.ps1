$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
& node (Join-Path $PSScriptRoot 'check_online_health.cjs')
exit $LASTEXITCODE
