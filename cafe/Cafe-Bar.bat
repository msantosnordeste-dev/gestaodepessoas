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
function Estado {
  $n = Impressora
  $r = @{ ok = [bool]$n; impressora = $n; versao = 5; papeis = @(); lista = @(Lista) }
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
function Imprimir([byte[]]$b) {
  $n = Impressora
  if (-not $n) { throw 'Impressora nao encontrada' }
  $t = [CafeFila]::Envia($n, $b)
  if ($t -ne $b.Length) { throw ('A impressora recebeu {0} de {1} bytes' -f $t, $b.Length) }
  return @{ ok = $true; folha = 'direto na fila' }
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
      Responde $c 200 (Imprimir $m.ToArray())
      return
    }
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
