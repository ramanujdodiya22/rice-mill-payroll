if ($env:USERNAME -ne "WDAGUtilityAccount") { throw "Sandbox guest only" }
$ErrorActionPreference = 'Stop'
try {
    if (Get-Command flutter.exe,cl.exe -ErrorAction SilentlyContinue) { throw 'Development tools detected' }
    $p = Start-Process C:\Packages\RiceMillPayroll-Setup.exe -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=C:\Payroll' -PassThru
    if (!$p.WaitForExit(120000) -or $p.ExitCode -ne 0) { throw 'Offline installation failed' }
    & C:\Packages\start.ps1 C:\Payroll
    Expand-Archive C:\Packages\RiceMillPayroll-Windows-Portable.zip C:\Portable
    & C:\Packages\start.ps1 C:\Portable
    'PASS' | Set-Content C:\Results\result.txt
} catch {
    $_.ToString() | Set-Content C:\Results\result.txt
} finally {
    New-Item C:\Results\done -ItemType File
    shutdown.exe /s /t 0
}
