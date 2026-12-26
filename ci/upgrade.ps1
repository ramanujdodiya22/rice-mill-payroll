$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or
    (Get-ChildItem $env:APPDATA -Recurse -Filter rice_mill_payroll.sqlite -ErrorAction SilentlyContinue)) {
    throw 'Requires an empty disposable GitHub runner'
}
$folder = Join-Path $env:RUNNER_TEMP PayrollUpgrade
$old = Join-Path $env:RUNNER_TEMP previous.exe
$url = "https://github.com/$env:GITHUB_REPOSITORY/releases/latest/download/RiceMillPayroll-Setup.exe"
Invoke-WebRequest $url -OutFile $old
$hash = (Invoke-RestMethod "$url.sha256").Trim()
if ((Get-FileHash $old).Hash -ne $hash) { throw 'Previous installer checksum mismatch' }
foreach ($phase in 'seed','verify') {
    $file = if ($phase -eq 'seed') { $old } else { 'dist/RiceMillPayroll-Setup.exe' }
    $p = Start-Process $file -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=`"$folder`"" -PassThru
    if (!$p.WaitForExit(120000) -or $p.ExitCode -ne 0) { throw "Installation failed: $phase" }
    & "$PSScriptRoot/start.ps1" $folder
    python "$PSScriptRoot/check_data.py" $phase
    if ($LASTEXITCODE) { throw "Database check failed: $phase" }
}
