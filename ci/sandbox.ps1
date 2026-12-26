$ErrorActionPreference = 'Stop'
$inputDir = Join-Path $env:RUNNER_TEMP "payroll-input-$env:GITHUB_RUN_ID-$env:GITHUB_RUN_ATTEMPT"
$out = "$inputDir-result"
New-Item -ItemType Directory -Path $inputDir,$out | Out-Null
Copy-Item dist/RiceMillPayroll-Setup.exe,dist/RiceMillPayroll-Windows-Portable.zip,ci/start.ps1,ci/guest.ps1 -Destination $inputDir
$config = "$inputDir.wsb"
@"
<Configuration>
<Networking>Disable</Networking>
<ClipboardRedirection>Disable</ClipboardRedirection>
<MappedFolders>
<MappedFolder><HostFolder>$inputDir</HostFolder><SandboxFolder>C:\Packages</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
<MappedFolder><HostFolder>$out</HostFolder><SandboxFolder>C:\Results</SandboxFolder><ReadOnly>false</ReadOnly></MappedFolder>
</MappedFolders>
<LogonCommand><Command>powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Packages\guest.ps1</Command></LogonCommand>
</Configuration>
"@ | Set-Content $config -Encoding utf8
Start-Process WindowsSandbox.exe -ArgumentList "`"$config`""
for ($i=0; $i -lt 150; $i++) {
    Start-Sleep 2
    if (Test-Path "$out/done") {
        $result = Get-Content "$out/result.txt" -Raw
        if ($result.Trim() -ne 'PASS') { throw $result }
        return
    }
}
throw 'Offline Windows Sandbox test timed out'
