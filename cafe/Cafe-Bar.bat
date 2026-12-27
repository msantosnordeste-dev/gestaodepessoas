@echo off
rem Pedidos do Cafe: liga a impressao direta na impressora de pedidos, agora e sempre que o Windows iniciar, e cria o icone Cafe - Bar.
rem Nao instala programas e nao precisa de administrador. O script de impressao esta no fim deste arquivo, em texto.
setlocal
set "ARQ=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:ARQ); $m='#### IMPRIME'+' ####'; $ps=$t.Substring($t.IndexOf($m)+$m.Length); $dir=Join-Path $env:LOCALAPPDATA 'CafeBar'; New-Item -ItemType Directory -Force $dir | Out-Null; $f=Join-Path $dir 'imprime.ps1'; [IO.File]::WriteAllText($f,$ps); Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*CafeBar*' -and $_.Name -match '^(powershell|chrome|msedge)\.exe$' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; $q=[char]34; $w=New-Object -ComObject WScript.Shell; $s=$w.CreateShortcut([Environment]::GetFolderPath('Desktop')+'\Cafe - Bar.lnk'); $s.TargetPath=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'; $s.Arguments='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File '+$q+$f+$q; $s.WindowStyle=7; $s.WorkingDirectory=$dir; $s.IconLocation=(Join-Path $env:SystemRoot 'System32\shell32.dll')+',16'; $s.Save(); $b=$w.CreateShortcut([Environment]::GetFolderPath('Startup')+'\Cafe - Impressao.lnk'); $b.TargetPath=$s.TargetPath; $b.Arguments=$s.Arguments+' -Fundo'; $b.WindowStyle=7; $b.WorkingDirectory=$dir; $b.Save(); Start-Process -FilePath $s.TargetPath -ArgumentList $b.Arguments -WindowStyle Hidden; $l=@(Get-CimInstance Win32_Printer); $p=$l | Where-Object { $_.Name -match 'elgin|\bi[789]\b' -and $_.Name -notmatch 'L42' } | Sort-Object Default -Descending | Select-Object -First 1; if($p){ Write-Host ('Impressora de pedidos: '+$p.Name) } else { Write-Host 'Nao achei a Elgin. Escolha a impressora nos ajustes da tela do bar.' }; Write-Host 'Pronto: a impressao esta ligada e vai ligar sozinha com o Windows. Volte para a tela do cafe.'"
echo.
pause
exit /b

#### IMPRIME ####
# Cafe - Bar: abre a tela do bar e imprime os pedidos direto na impressora termica, sem a janela e sem o rodape do Chrome.
# Atende so neste computador (localhost) e so pedidos vindos do site abaixo. Liga junto com o Windows e fica rodando em segundo plano, com ou sem a tela aberta.
param([switch]$Fundo)
$ErrorActionPreference = 'Stop'
$site = 'https://www.soubrasileirissima.app.br'
$porta = 47832
$pasta = Join-Path $env:LOCALAPPDATA 'CafeBar'
$nav = $env:CAFE_NAV
if (-not $nav) { foreach ($p in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")) { if (Test-Path $p) { $nav = $p; break } } }
Add-Type -AssemblyName System.Drawing

function Lista { return @([System.Drawing.Printing.PrinterSettings]::InstalledPrinters | ForEach-Object { [string]$_ }) }
$escolha = Join-Path $pasta 'impressora.txt'
# 1) a escolhida na tela do bar; 2) Elgin (a padrao do Windows, se for uma delas); 3) outra termica conhecida
function Impressora {
  $t = Lista
  if (Test-Path $escolha) { $e = ([IO.File]::ReadAllText($escolha)).Trim(); if ($t -contains $e) { return $e } }
  $padrao = [string](New-Object System.Drawing.Printing.PrinterSettings).PrinterName
  foreach ($r in @('^(?!.*L42).*(elgin|\bi[789]\b)', 'MP-4200|Bematech', 'TM-T|Daruma|Tanca|Termica|Thermal|POS-?80|80mm')) {
    $a = @($t | Where-Object { $_ -match $r })
    if ($a -contains $padrao) { return $padrao }
    if ($a.Count) { return [string]$a[0] }
  }
  return $null
}
# impressora de etiquetas (Argox): so para as etiquetas de preco pedidas pelo app
function Etiquetadora {
  $a = @(Lista | Where-Object { $_ -match 'argox|OS-?214' })
  if ($a.Count) { return [string]$a[0] }
  return $null
}
# o que o Windows diz da impressora: desligada, pausada, sem papel, e quantos documentos estao parados na fila
try { Add-Type -AssemblyName System.Printing } catch { }
function Situacao([string]$n) {
  $r = @{ docs = 0; aviso = ''; porta = '' }
  if (-not $n) { return $r }
  $a = @()
  try {
    $w = Get-CimInstance Win32_Printer | Where-Object { $_.Name -eq $n } | Select-Object -First 1
    $r.porta = [string]$w.PortName
    if ($w.WorkOffline) { $a += 'marcada como offline no Windows' }
  } catch { }
  try {
    $s = New-Object System.Printing.LocalPrintServer
    $f = $s.GetPrintQueue($n)
    $f.Refresh()
    $r.docs = [int]$f.NumberOfJobs
    if ($f.IsPaused) { $a += 'pausada' }
    if ($f.IsOffline -and -not $a.Count) { $a += 'desligada ou sem cabo' }
    if ($f.IsOutOfPaper) { $a += 'sem papel' }
    if ($f.IsDoorOpened) { $a += 'com a tampa aberta' }
    if ($f.IsPaperJammed) { $a += 'com papel preso' }
    if ($f.IsInError -and -not $a.Count) { $a += 'com erro' }
    $s.Dispose()
  } catch { }
  $r.aviso = ($a -join ', ')
  return $r
}
# limpa o que ficou parado na fila dos pedidos e religa a impressora
function Destrava {
  $n = Impressora
  if (-not $n) { throw 'Impressora nao encontrada' }
  $w = Get-CimInstance Win32_Printer | Where-Object { $_.Name -eq $n } | Select-Object -First 1
  try { [void](Invoke-CimMethod -InputObject $w -MethodName CancelAllJobs) } catch { }
  try { [void](Invoke-CimMethod -InputObject $w -MethodName Resume) } catch { }
  if ($w.WorkOffline) { try { Set-CimInstance -InputObject $w -Property @{ WorkOffline = $false } } catch { } }
  Start-Sleep -Milliseconds 800
  return (Estado)
}
function Estado {
  $n = Impressora
  $r = @{ ok = [bool]$n; impressora = $n; versao = 8; etiqueta = (Etiquetadora); fila = (Situacao $n); papeis = @(); lista = @(Lista) }
  if ($n) {
    $s = New-Object System.Drawing.Printing.PrinterSettings
    $s.PrinterName = $n
    $g = $s.CreateMeasurementGraphics(); $r.dpi = [int][Math]::Round($g.DpiX); $g.Dispose()
    $r.papel = $s.DefaultPageSettings.PaperSize.PaperName
    foreach ($p in $s.PaperSizes) { if ($r.papeis.Count -lt 30) { $r.papeis += ('{0} {1}x{2} {3}' -f $p.PaperName, $p.Width, $p.Height, $p.RawKind) } }
  }
  return $r
}
# envia os bytes prontos (imagem e corte, montados pela tela do bar) para a fila da impressora, sem passar pelo driver
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class CafeFila {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  public class Doc { public string Nome; public string Saida; public string Tipo; }
  [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "OpenPrinterW")] static extern bool OpenPrinter(string nome, out IntPtr h, IntPtr d);
  [DllImport("winspool.drv", SetLastError = true)] static extern bool ClosePrinter(IntPtr h);
  [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "StartDocPrinterW")] static extern int StartDocPrinter(IntPtr h, int nivel, [In] Doc d);
  [DllImport("winspool.drv", SetLastError = true)] static extern bool EndDocPrinter(IntPtr h);
  [DllImport("winspool.drv", SetLastError = true)] static extern bool StartPagePrinter(IntPtr h);
  [DllImport("winspool.drv", SetLastError = true)] static extern bool EndPagePrinter(IntPtr h);
  [DllImport("winspool.drv", SetLastError = true)] static extern bool WritePrinter(IntPtr h, byte[] b, int n, out int feito);
  public static int Envia(string impressora, byte[] b) {
    IntPtr h; int t = 0;
    if (!OpenPrinter(impressora, out h, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
    try {
      Doc d = new Doc(); d.Nome = "Pedido do cafe"; d.Tipo = "RAW";
      if (StartDocPrinter(h, 1, d) == 0) throw new Win32Exception(Marshal.GetLastWin32Error());
      try {
        if (!StartPagePrinter(h)) throw new Win32Exception(Marshal.GetLastWin32Error());
        if (!WritePrinter(h, b, b.Length, out t)) throw new Win32Exception(Marshal.GetLastWin32Error());
        EndPagePrinter(h);
      } finally { EndDocPrinter(h); }
    } finally { ClosePrinter(h); }
    return t;
  }
}
'@
function Espera([string]$n) {
  # o Windows aceita o pedido mesmo com a impressora desligada; so esta impresso quando sai da fila
  $f = @{ docs = 0 }
  for ($i = 0; $i -lt 12; $i++) {
    try { $s = New-Object System.Printing.LocalPrintServer; $k = $s.GetPrintQueue($n); $k.Refresh(); $f.docs = [int]$k.NumberOfJobs; $s.Dispose() } catch { $f.docs = 0 }
    if ($f.docs -eq 0) { break }
    Start-Sleep -Milliseconds 350
  }
  if ($f.docs -gt 0) { $f = Situacao $n }
  return $f
}
# pelo driver do Windows, o mesmo caminho da pagina de teste, para impressora que ignora os comandos diretos
function PeloDriver([byte[]]$b) {
  $n = Impressora
  if (-not $n) { throw 'Impressora nao encontrada' }
  $script:img = [System.Drawing.Image]::FromStream((New-Object System.IO.MemoryStream(, $b)))
  $script:feito = 0
  $script:folha = ''
  $d = New-Object System.Drawing.Printing.PrintDocument
  try {
    $d.PrinterSettings.PrinterName = $n
    $d.DocumentName = 'Pedido do cafe'
    $d.PrintController = New-Object System.Drawing.Printing.StandardPrintController
    $alt = [int][Math]::Ceiling($script:img.Height / 203.0 * 100) + 4
    $d.DefaultPageSettings.PaperSize = New-Object System.Drawing.Printing.PaperSize('Pedido', 283, $alt)
    $d.DefaultPageSettings.Margins = New-Object System.Drawing.Printing.Margins(0, 0, 0, 0)
    $d.OriginAtMargins = $false
    $d.add_PrintPage({
      param($quem, $e)
      $g = $e.Graphics
      $g.PageUnit = [System.Drawing.GraphicsUnit]::Pixel
      $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
      $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
      $util = $e.PageSettings.PrintableArea
      $larg = $util.Width / 100 * $g.DpiX
      $k = [Math]::Min(1.0, $larg / $script:img.Width)
      if ($k -gt 0.97) { $k = 1.0 }
      $cabe = [int][Math]::Floor($util.Height / 100 * $g.DpiY / $k)
      $h = $script:img.Height - $script:feito
      if ($cabe -gt 0 -and $h -gt $cabe) { $h = $cabe }
      $x = [int][Math]::Max(0, ($larg - $script:img.Width * $k) / 2)
      $dst = New-Object System.Drawing.Rectangle($x, 0, [int]($script:img.Width * $k), [int]($h * $k))
      $src = New-Object System.Drawing.Rectangle(0, $script:feito, $script:img.Width, $h)
      $g.DrawImage($script:img, $dst, $src, [System.Drawing.GraphicsUnit]::Pixel)
      $script:feito += $h
      $script:folha = ('pelo driver: papel {0}x{1} util {2}x{3} dpi {4}' -f $e.PageSettings.PaperSize.Width, $e.PageSettings.PaperSize.Height, $util.Width, $util.Height, $g.DpiX)
      $e.HasMorePages = ($script:feito -lt $script:img.Height)
    })
    $d.Print()
  } finally { $script:img.Dispose(); $d.Dispose() }
  return @{ ok = $true; folha = $script:folha; fila = (Espera $n) }
}
function Imprimir([byte[]]$b) {
  $n = Impressora
  if (-not $n) { throw 'Impressora nao encontrada' }
  $t = [CafeFila]::Envia($n, $b)
  if ($t -ne $b.Length) { throw ('A impressora recebeu {0} de {1} bytes' -f $t, $b.Length) }
  return @{ ok = $true; folha = 'direto na fila'; fila = (Espera $n) }
}
# cada pagina chega como imagem pronta, na medida da etiqueta (8 pontos por mm); aqui so e colocada na folha, pelo driver
function Etiquetas([string]$txt) {
  $n = Etiquetadora
  if (-not $n) { throw 'Argox nao encontrada neste computador' }
  $o = $txt | ConvertFrom-Json
  $script:pags = @($o.paginas)
  if ($script:pags.Count -lt 1 -or $script:pags.Count -gt 60) { throw 'Quantidade de paginas invalida' }
  $script:k = 0
  $script:med = ''
  $d = New-Object System.Drawing.Printing.PrintDocument
  try {
    $d.PrinterSettings.PrinterName = $n
    $d.DocumentName = 'Etiquetas de preco'
    $d.PrintController = New-Object System.Drawing.Printing.StandardPrintController
    $d.OriginAtMargins = $false
    $d.add_QueryPageSettings({
      param($quem, $e)
      $p = $script:pags[$script:k]
      $e.PageSettings.Landscape = $false
      $e.PageSettings.Margins = New-Object System.Drawing.Printing.Margins(0, 0, 0, 0)
      $e.PageSettings.PaperSize = New-Object System.Drawing.Printing.PaperSize('Etiqueta', [int][Math]::Round($p.w / 0.254), [int][Math]::Round($p.h / 0.254))
    })
    $d.add_PrintPage({
      param($quem, $e)
      $p = $script:pags[$script:k]
      $m = New-Object System.IO.MemoryStream(, [Convert]::FromBase64String($p.png))
      $im = [System.Drawing.Image]::FromStream($m)
      $g = $e.Graphics
      $g.PageUnit = [System.Drawing.GraphicsUnit]::Pixel
      $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
      $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
      $lx = [int][Math]::Round($im.Width * $g.DpiX / 203.2)
      $ay = [int][Math]::Round($im.Height * $g.DpiY / 203.2)
      if ([Math]::Abs($lx - $im.Width) -le 3) { $lx = $im.Width; $ay = $im.Height }
      $x = -[int][Math]::Round($e.PageSettings.HardMarginX * $g.DpiX / 100)
      $y = [int][Math]::Round(($e.PageBounds.Height - $e.PageSettings.HardMarginY) * $g.DpiY / 100) - $ay
      $g.DrawImage($im, (New-Object System.Drawing.Rectangle($x, $y, $lx, $ay)))
      $script:med = ('{0} | folha {1}x{2} | margem {3},{4} | {5} dpi' -f $n, $e.PageBounds.Width, $e.PageBounds.Height, $e.PageSettings.HardMarginX, $e.PageSettings.HardMarginY, $g.DpiX)
      $im.Dispose(); $m.Dispose()
      $script:k++
      $e.HasMorePages = ($script:k -lt $script:pags.Count)
    })
    $d.Print()
  } finally { $d.Dispose() }
  if ($script:k -ne $script:pags.Count) { throw 'A impressora de etiquetas nao recebeu todas as paginas' }
  return @{ ok = $true; folha = $script:med }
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
    if ($q.HttpMethod -eq 'POST' -and $q.Url.AbsolutePath -eq '/cru') {
      if ($q.ContentLength64 -le 0 -or $q.ContentLength64 -gt 4MB) { Responde $c 413 @{ ok = $false }; return }
      $m = New-Object System.IO.MemoryStream
      $q.InputStream.CopyTo($m)
      if ($q.QueryString['modo'] -eq 'driver') { Responde $c 200 (PeloDriver $m.ToArray()) } else { Responde $c 200 (Imprimir $m.ToArray()) }
      return
    }
    if ($q.HttpMethod -eq 'POST' -and $q.Url.AbsolutePath -eq '/etiquetas') {
      if ($q.ContentLength64 -le 0 -or $q.ContentLength64 -gt 16MB) { Responde $c 413 @{ ok = $false }; return }
      Responde $c 200 (Etiquetas (New-Object System.IO.StreamReader($q.InputStream, [Text.Encoding]::UTF8)).ReadToEnd())
      return
    }
    if ($q.HttpMethod -eq 'POST' -and $q.Url.AbsolutePath -eq '/destrava') { Responde $c 200 (Destrava); return }
    if ($q.HttpMethod -eq 'POST' -and $q.Url.AbsolutePath -eq '/impressora') {
      $n = (New-Object System.IO.StreamReader($q.InputStream, [Text.Encoding]::UTF8)).ReadToEnd().Trim()
      if (@(Lista) -notcontains $n) { Responde $c 400 @{ ok = $false }; return }
      [IO.File]::WriteAllText($escolha, $n)
      Responde $c 200 (Estado)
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
# pelo icone abre a tela; ao ligar o Windows (-Fundo) so deixa a impressao pronta
if (-not $Fundo -and -not $env:CAFE_TESTE) { Start-Process -FilePath $nav -ArgumentList $abre }
if (-not $serve) { exit }
while ($true) {
  try { Atende ($l.GetContext()) }
  catch {
    if (-not $l.IsListening) { Start-Sleep -Seconds 2; try { $l = New-Object System.Net.HttpListener; $l.Prefixes.Add("http://localhost:$porta/"); $l.Start() } catch { } }
  }
}
