$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $projectRoot
$localJava = Get-ChildItem (Join-Path $projectRoot '.dart_tool/java21') -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
if ($localJava) {
    $env:JAVA_HOME = $localJava.FullName
    $env:PATH = (Join-Path $env:JAVA_HOME 'bin') + ';' + $env:PATH
}
$env:FIREBASE_EMULATORS_PATH = Join-Path $projectRoot '.dart_tool/emulators'
if (!(Test-Path -LiteralPath '.dart_tool/online-rule-fixtures.json')) {
    throw 'Generate fixtures first: flutter test --no-pub --dart-define=EXPORT_RULE_FIXTURES=true test/online_protocol_test.dart'
}
& firebase.cmd emulators:exec --only 'firestore,auth' --config firebase.emulators.json --project demo-castle-heros 'node tools/test_online_security.cjs --emulator'
exit $LASTEXITCODE
