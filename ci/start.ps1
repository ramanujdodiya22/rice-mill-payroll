param([string]$Folder)
$ErrorActionPreference = 'Stop'
$exe = Join-Path $Folder 'rice_mill_payroll.exe'
$app = Get-Process -Name rice_mill_payroll -ErrorAction SilentlyContinue | Where-Object Path -eq $exe
if (!$app) { $app = Start-Process -FilePath $exe -PassThru }
try {
    for ($i=0; $i -lt 60; $i++) {
        Start-Sleep -Seconds 1
        $app.Refresh()
        if ($app.HasExited) { throw "Payroll exited: $($app.ExitCode)" }
        if ($app.MainWindowHandle -ne 0 -and $app.Responding -and
            (Get-ChildItem $env:APPDATA -Recurse -Filter rice_mill_payroll.sqlite -ErrorAction SilentlyContinue)) {
            $libraries = $app.Modules | ForEach-Object { $_.FileName }
            foreach ($dll in 'msvcp140.dll','vcruntime140.dll') {
                if ($libraries -notcontains (Join-Path $Folder $dll)) { throw "Local $dll not loaded" }
            }
            if (!$app.CloseMainWindow() -or !$app.WaitForExit(15000)) { throw 'Payroll did not close' }
            return
        }
    }
    throw 'No responsive payroll window and database'
} finally {
    if (!$app.HasExited) { $app.Kill() }
}
