# LOCALLLM1 起動
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-Location $PSScriptRoot
$c = Get-Content config.json -Raw -Encoding UTF8 | ConvertFrom-Json
$key = (Get-Content api-key.txt -Raw).Trim()

$pc = ''
$ts = "$env:ProgramFiles\Tailscale\tailscale.exe"
if (Test-Path $ts) {
  try { $pc = ((& $ts status --json) -join "`n" | ConvertFrom-Json).Self.DNSName.TrimEnd('.').ToLower() } catch { }
}
$url = "http://127.0.0.1:$($c.port)/#key=$key&pc=$pc"

$busy = Get-NetTCPConnection -LocalPort $c.port -State Listen -ErrorAction SilentlyContinue
if ($busy) {
  if ((Get-Process -Id $busy[0].OwningProcess).ProcessName -eq 'llama-server') { Write-Host 'すでに起動しています。'; Start-Process $url }
  else { Write-Host "ポート $($c.port) を別のソフトが使っています。" -ForegroundColor Red }
  return
}

# 相対パスで渡す（日本語のフォルダ名でも確実に読めるように）
$a = @('-m', $c.model, '-c', $c.ctx, '-np', '1', '--jinja',
       '--host', '127.0.0.1', '--port', $c.port, '--path', 'web', '--api-key-file', 'api-key.txt',
       '--cors-origins', 'https://satoshibjj.github.io', '--cors-headers', 'Authorization,Content-Type',
       '--temp', '1.0', '--top-p', '0.95', '--top-k', '64', '--min-p', '0')
if ($c.mmproj) { $a += @('--mmproj', $c.mmproj); if (-not $c.mmprojGpu) { $a += '--no-mmproj-offload' } }
Write-Host 'AIを読み込んでいます。この窓を閉じるとAIも止まります。' -ForegroundColor Cyan
$p = Start-Process -FilePath (Join-Path $PSScriptRoot $c.exe) -ArgumentList $a -WorkingDirectory $PSScriptRoot -NoNewWindow -PassThru
$null = $p.Handle
$ready = $false
for ($i = 0; $i -lt 450 -and -not $p.HasExited; $i++) {
  Start-Sleep 2
  try { if ((Invoke-WebRequest "http://127.0.0.1:$($c.port)/health" -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) { $ready = $true; break } } catch { }
}
if ($ready) {
  Write-Host "`n準備できました。スマホ用アドレス: $pc" -ForegroundColor Green
  # PC内の画面が開けない版だった場合は、GitHub Pages の画面を使う
  try { $null = Invoke-WebRequest "http://127.0.0.1:$($c.port)/" -UseBasicParsing -TimeoutSec 10 }
  catch { if ($pc) { $url = "https://satoshibjj.github.io/LOCALLLM1/#key=$key&pc=$pc" } }
  Start-Process $url
}
$p.WaitForExit()
Write-Host "`nAIが停止しました（コード $($p.ExitCode)）。" -ForegroundColor Yellow
if (-not $ready) { Write-Host 'メモリ不足の場合は、setup.bat をもう一度実行して小さい種類を選んでください。' }
