# Build-from-Source Instructions (Windows Desktop)

## Prerequisites
- **Flutter SDK** (`>= 3.22` / Dart `>= 3.4`) with Windows desktop enabled (`flutter config --enable-windows-desktop`)
- **Visual Studio 2022** with *Desktop development with C++* workload
- *(Optional)* **Inno Setup 6** for building `RiceMillPayroll-Setup.exe`

## Steps
```powershell
# 1. Clone the repository
git clone https://github.com/ramanujdodiya22/rice-mill-payroll.git
cd rice-mill-payroll

# 2. Generate Windows runner files (if not already present)
flutter create --platforms=windows --project-name rice_mill_payroll _tmp_win
Copy-Item -Recurse -Force _tmp_win/windows ./windows
Remove-Item -Recurse -Force _tmp_win

# 3. Install dependencies & generate Drift database code
flutter pub get
dart run build_runner build --delete-conflicting-outputs

# 4. Run automated tests
flutter test

# 5. Build Release .exe
flutter build windows --release
# Output: build\windows\x64\runner\Release\rice_mill_payroll.exe

# 6. (Optional) Build Windows Installer (.exe)
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\rice_mill_payroll.iss
# Output: dist\RiceMillPayroll-Setup.exe
```
