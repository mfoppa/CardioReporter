<#
  Abrir_Laudos_local.ps1
  Sobe um servidor LOCAL (localhost) para servir os laudos desta pasta,
  sem .exe e sem admin. So escuta em 127.0.0.1 (nada exposto na rede).
  Assim o navegador libera "salvar na pasta escolhida" (RTF/JSON + PDF).

  USO (duplo-clique pode nao rodar .ps1; use o comando):
    powershell -ExecutionPolicy Bypass -File ".\Abrir_Laudos_local.ps1"
  Deixe a janela aberta enquanto usa. Feche-a (ou Ctrl+C) para encerrar.
#>
param([int]$Port = 8765)
$ErrorActionPreference = 'Stop'

$root = $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
$rootResolved = [System.IO.Path]::GetFullPath($root)

$mime = @{
  '.html'='text/html; charset=utf-8'; '.htm'='text/html; charset=utf-8';
  '.js'='text/javascript; charset=utf-8'; '.css'='text/css; charset=utf-8';
  '.json'='application/json; charset=utf-8'; '.txt'='text/plain; charset=utf-8';
  '.png'='image/png'; '.jpg'='image/jpeg'; '.jpeg'='image/jpeg'; '.gif'='image/gif';
  '.svg'='image/svg+xml'; '.pdf'='application/pdf'; '.ico'='image/x-icon'
}

try {
  $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
  $listener.Start()
} catch {
  Write-Host "Nao consegui abrir a porta $Port (pode estar em uso). Detalhe: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host "Feche o outro uso ou rode com outra porta:  ... -File `".\Abrir_Laudos_local.ps1`" -Port 8766"
  Read-Host "Enter para sair"; exit 1
}

$url = "http://localhost:$Port/"
Write-Host "CardioReporter - servidor local" -ForegroundColor Cyan
Write-Host "Pasta servida: $rootResolved"
Write-Host "Abra no navegador: $url"
Write-Host "Deixe esta janela aberta enquanto usa os laudos. Feche-a (ou Ctrl+C) para encerrar." -ForegroundColor Yellow
try { Start-Process $url } catch {}

while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $stream = $client.GetStream()
    $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII)
    $requestLine = $reader.ReadLine()
    if (-not $requestLine) { $client.Close(); continue }
    while (($h = $reader.ReadLine()) -ne $null -and $h -ne '') { }   # descarta headers

    $parts = $requestLine.Split(' ')
    $path = if ($parts.Length -ge 2) { $parts[1] } else { '/' }
    $qi = $path.IndexOf('?'); if ($qi -ge 0) { $path = $path.Substring(0, $qi) }
    $path = [System.Uri]::UnescapeDataString($path)
    if ($path -eq '/' -or $path -eq '') { $path = '/index.html' }

    $rel  = $path.TrimStart('/').Replace('/', '\')
    $full = [System.IO.Path]::GetFullPath((Join-Path $rootResolved $rel))

    $writer = New-Object System.IO.BinaryWriter($stream)
    if ($full.StartsWith($rootResolved, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $full -PathType Leaf)) {
      $bytes = [System.IO.File]::ReadAllBytes($full)
      $ext = [System.IO.Path]::GetExtension($full).ToLower()
      $ct = if ($mime.ContainsKey($ext)) { $mime[$ext] } else { 'application/octet-stream' }
      $header = "HTTP/1.0 200 OK`r`nContent-Type: $ct`r`nContent-Length: $($bytes.Length)`r`nConnection: close`r`n`r`n"
      $writer.Write([System.Text.Encoding]::ASCII.GetBytes($header))
      $writer.Write($bytes)
    } else {
      $body = [System.Text.Encoding]::UTF8.GetBytes("404 Not Found: $path")
      $header = "HTTP/1.0 404 Not Found`r`nContent-Type: text/plain; charset=utf-8`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n"
      $writer.Write([System.Text.Encoding]::ASCII.GetBytes($header))
      $writer.Write($body)
    }
    $writer.Flush()
  } catch {
  } finally {
    $client.Close()
  }
}
