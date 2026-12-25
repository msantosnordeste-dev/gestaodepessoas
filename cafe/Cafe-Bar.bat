@echo off
rem Pedidos do Cafe: cria o icone Cafe - Bar, que abre a tela do bar e imprime direto na Bematech.
rem Nao instala programas e nao precisa de administrador. O script de impressao esta no fim deste arquivo, em texto.
setlocal
set "ARQ=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:ARQ); $m='#### IMPRIME'+' ####'; $ps=$t.Substring($t.IndexOf($m)+$m.Length); $dir=Join-Path $env:LOCALAPPDATA 'CafeBar'; New-Item -ItemType Directory -Force $dir | Out-Null; $f=Join-Path $dir 'imprime.ps1'; [IO.File]::WriteAllText($f,$ps); Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*CafeBar*' -and $_.Name -match '^(powershell|chrome|msedge)\.exe$' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; $q=[char]34; $w=New-Object -ComObject WScript.Shell; $s=$w.CreateShortcut([Environment]::GetFolderPath('Desktop')+'\Cafe - Bar.lnk'); $s.TargetPath=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'; $s.Arguments='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File '+$q+$f+$q; $s.WindowStyle=7; $s.WorkingDirectory=$dir; $s.IconLocation=(Join-Path $env:SystemRoot 'System32\shell32.dll')+',16'; $s.Save(); $p=Get-CimInstance Win32_Printer | Where-Object { $_.Name -match 'MP-4200|Bematech' } | Select-Object -First 1; if($p){ Set-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Windows' LegacyDefaultPrinterMode 1; Invoke-CimMethod -InputObject $p -MethodName SetDefaultPrinter | Out-Null; Write-Host ('Impressora: '+$p.Name) } else { Write-Host 'ATENCAO: nao achei a Bematech neste computador. Instale a impressora e rode este arquivo de novo.' }; Write-Host 'Pronto: abra o icone Cafe - Bar na area de trabalho.'"
echo.
pause
exit /b

#### IMPRIME ####
# Cafe - Bar: abre a tela do bar e imprime os pedidos direto na Bematech, sem a janela e sem o rodape do Chrome.
# Atende so neste computador (localhost) e so pedidos vindos do site abaixo. Fecha sozinho quando a tela do bar e fechada.
$ErrorActionPreference = 'Stop'
$site = 'https://www.soubrasileirissima.app.br'
$porta = 47832
$pasta = Join-Path $env:LOCALAPPDATA 'CafeBar'
$nav = $env:CAFE_NAV
if (-not $nav) { foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")) { if (Test-Path $p) { $nav = $p; break } } }
Add-Type -AssemblyName System.Drawing

function Impressora {
  $t = @([System.Drawing.Printing.PrinterSettings]::InstalledPrinters)
  $a = @($t | Where-Object { $_ -match 'MP-4200|Bematech' })
  if ($a.Count) { return [string]$a[0] }
  return $null
}
function Estado {
  $n = Impressora
  $r = @{ ok = [bool]$n; impressora = $n; versao = 2; papeis = @() }
  if ($n) {
    $s = New-Object System.Drawing.Printing.PrinterSettings
    $s.PrinterName = $n
    $r.dpi = $s.DefaultPageSettings.PrinterResolution.X
    $r.papel = $s.DefaultPageSettings.PaperSize.PaperName
    foreach ($p in $s.PaperSizes) { if ($r.papeis.Count -lt 30) { $r.papeis += ('{0} {1}x{2} {3}' -f $p.PaperName, $p.Width, $p.Height, $p.RawKind) } }
  }
  return $r
}
function Imprimir([byte[]]$b) {
  $n = Impressora
  if (-not $n) { throw 'Bematech nao encontrada' }
  $script:img = [System.Drawing.Image]::FromStream((New-Object System.IO.MemoryStream(, $b)))
  try {
    $d = New-Object System.Drawing.Printing.PrintDocument
    $d.PrinterSettings.PrinterName = $n
    $d.DocumentName = 'Pedido do cafe'
    $d.PrintController = New-Object System.Drawing.Printing.StandardPrintController
    # 8 pontos por milimetro; a folha tem a altura exata do pedido
    $alt = [int][Math]::Ceiling($script:img.Height / 8.0 / 25.4 * 100) + 4
    $d.DefaultPageSettings.PaperSize = New-Object System.Drawing.Printing.PaperSize('Pedido', 315, $alt)
    $d.DefaultPageSettings.Margins = New-Object System.Drawing.Printing.Margins(0, 0, 0, 0)
    $d.OriginAtMargins = $false
    $script:feito = 0
    $script:folha = ''
    $d.add_PrintPage({
        param($s, $e)
        $g = $e.Graphics
        $g.PageUnit = [System.Drawing.GraphicsUnit]::Pixel
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
        # 200 a 206 dpi: um ponto da imagem = um ponto da impressora; outra resolucao: ajusta
        $k = 1.0
        if ($g.DpiX -lt 199 -or $g.DpiX -gt 207) { $k = $g.DpiX / 203.2 }
        $util = $e.PageSettings.PrintableArea
        $larg = $util.Width / 100 * $g.DpiX
        $cabe = [int][Math]::Floor($util.Height / 100 * $g.DpiY / $k)
        $resto = $script:img.Height - $script:feito
        $h = [Math]::Min($resto, $cabe)
        if ($h -le 0) { $h = $resto }
        $x = [int][Math]::Max(0, ($larg - $script:img.Width * $k) / 2)
        $dst = New-Object System.Drawing.Rectangle($x, 0, [int]($script:img.Width * $k), [int]($h * $k))
        $src = New-Object System.Drawing.Rectangle(0, $script:feito, $script:img.Width, $h)
        $g.DrawImage($script:img, $dst, $src, [System.Drawing.GraphicsUnit]::Pixel)
        $script:feito += $h
        $script:folha = ('papel {0}x{1} util {2}x{3} dpi {4}' -f $e.PageSettings.PaperSize.Width, $e.PageSettings.PaperSize.Height, $util.Width, $util.Height, $g.DpiX)
        $e.HasMorePages = ($script:feito -lt $script:img.Height)
      })
    $d.Print()
    return @{ ok = $true; folha = $script:folha }
  }
  finally { $script:img.Dispose() }
}
function Responde($c, [int]$st, $o) {
  $b = [Text.Encoding]::UTF8.GetBytes(($o | ConvertTo-Json -Compress -Depth 4))
  $c.Response.StatusCode = $st
  $c.Response.ContentType = 'application/json; charset=utf-8'
  $c.Response.ContentLength64 = $b.Length
  $c.Response.OutputStream.Write($b, 0, $b.Length)
  $c.Response.OutputStream.Close()
}
function Atende($c) {
  $q = $c.Request
  try {
    if ($q.Headers['Origin'] -ne $site) { Responde $c 403 @{ ok = $false }; return }
    $c.Response.Headers.Add('Access-Control-Allow-Origin', $site)
    $c.Response.Headers.Add('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
    $c.Response.Headers.Add('Access-Control-Allow-Headers', 'content-type')
    $c.Response.Headers.Add('Access-Control-Allow-Private-Network', 'true')
    if ($q.HttpMethod -eq 'OPTIONS') { Responde $c 200 @{ ok = $true }; return }
    if ($q.HttpMethod -eq 'GET' -and $q.Url.AbsolutePath -eq '/estado') { Responde $c 200 (Estado); return }
    if ($q.HttpMethod -eq 'POST' -and $q.Url.AbsolutePath -eq '/imprimir') {
      if ($q.ContentLength64 -le 0 -or $q.ContentLength64 -gt 4MB) { Responde $c 413 @{ ok = $false }; return }
      $m = New-Object System.IO.MemoryStream
      $q.InputStream.CopyTo($m)
      Responde $c 200 (Imprimir $m.ToArray())
      return
    }
    Responde $c 404 @{ ok = $false }
  }
  catch { try { Responde $c 500 @{ ok = $false; erro = [string]$_.Exception.Message } } catch { } }
}

$abre = @('--kiosk-printing', ('--user-data-dir="' + $pasta + '"'), '--no-first-run', '--no-default-browser-check', '--disable-background-timer-throttling', '--disable-backgrounding-occluded-windows', '--disable-features=LocalNetworkAccessChecks', ('--app=' + $site + '/cafe/#bar'))
$l = New-Object System.Net.HttpListener
$l.Prefixes.Add("http://localhost:$porta/")
$serve = $true
try { $l.Start() } catch { $serve = $false }
if (-not $env:CAFE_TESTE) { Start-Process -FilePath $nav -ArgumentList $abre }
if (-not $serve) { exit }
$vista = Get-Date
$conf = Get-Date
$t = $l.GetContextAsync()
while ($true) {
  if ($t.Wait(1000)) { $c = $t.Result; $t = $l.GetContextAsync(); Atende $c }
  if (-not $env:CAFE_TESTE -and ((Get-Date) - $conf).TotalSeconds -gt 15) {
    $conf = Get-Date
    # a tela do bar continua aberta?
    if (Get-CimInstance Win32_Process -Filter "Name='chrome.exe' OR Name='msedge.exe'" | Where-Object { $_.CommandLine -like '*CafeBar*' } | Select-Object -First 1) { $vista = $conf }
    elseif (($conf - $vista).TotalSeconds -gt 60) { break }
  }
}
$l.Stop()
