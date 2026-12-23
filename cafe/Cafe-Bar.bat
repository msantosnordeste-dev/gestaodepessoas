@echo off
rem Pedidos do Cafe: cria o atalho do bar (imprime sem perguntar) e deixa a Bematech como impressora padrao deste usuario.
rem Nao instala programas e nao precisa de administrador.
setlocal
set "NAV="
for %%P in ("%ProgramFiles%\Google\Chrome\Application\chrome.exe" "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" "%LocalAppData%\Google\Chrome\Application\chrome.exe" "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe" "%ProgramFiles%\Microsoft\Edge\Application\msedge.exe") do if not defined NAV if exist "%%~P" set "NAV=%%~P"
if not defined NAV (
  echo Nao achei o Google Chrome neste computador. Instale o Chrome e rode de novo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "$q=[char]34; $d=[Environment]::GetFolderPath('Desktop'); $s=(New-Object -ComObject WScript.Shell).CreateShortcut($d+'\Cafe - Bar.lnk'); $s.TargetPath=$env:NAV; $s.Arguments='--kiosk-printing --user-data-dir='+$q+$env:LOCALAPPDATA+'\CafeBar'+$q+' --no-first-run --no-default-browser-check --disable-background-timer-throttling --disable-backgrounding-occluded-windows --app=https://www.soubrasileirissima.app.br/cafe/#bar'; $s.Save(); $p=Get-CimInstance Win32_Printer | Where-Object { $_.Name -match 'MP-4200|Bematech' } | Select-Object -First 1; if($p){ Set-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Windows' LegacyDefaultPrinterMode 1; Invoke-CimMethod -InputObject $p -MethodName SetDefaultPrinter | Out-Null; Write-Host ('Impressora padrao: '+$p.Name) } else { Write-Host 'ATENCAO: nao achei a Bematech neste computador. Instale a impressora e rode este arquivo de novo.' }; Write-Host 'Pronto: use o icone Cafe - Bar na area de trabalho.'"
echo.
pause
