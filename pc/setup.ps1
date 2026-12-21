# LOCALLLM1 セットアップ（Windows 10/11・x64）
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$ModelRepo  = 'Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF'
$ModelBase  = 'Muse-Glimmer-1.5-30B-CHiPS-Abliterated-'
$VisionRepo = 'unsloth/Muse-Glimmer-1.5-30B-GGUF'
$VisionFile = 'mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf'
$Port = 18080
$Src  = Split-Path -Parent $PSScriptRoot

function Say($t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Ask($t) { (Read-Host "$t [y/N]") -match '^[yY]' }
function Get-Verified($Url, $Out, [long]$Size, $Sha) {
  if ((Test-Path $Out) -and (Get-Item $Out).Length -eq $Size) { Write-Host "  取得済み: $(Split-Path -Leaf $Out)" }
  else {
    $part = "$Out.part"
    if ((Test-Path $part) -and (Get-Item $part).Length -gt $Size) { Remove-Item $part }
    if (-not ((Test-Path $part) -and (Get-Item $part).Length -eq $Size)) {
      & curl.exe -L --fail --retry 10 --retry-delay 5 -C - -o $part $Url
      if ($LASTEXITCODE -ne 0) { throw "ダウンロードに失敗しました。もう一度 setup.bat を実行すると続きから再開します。" }
    }
    Move-Item -Force $part $Out
  }
  if ($Sha) {
    Write-Host '  壊れていないか確認中...'
    if ((Get-FileHash $Out -Algorithm SHA256).Hash -ne $Sha) { Remove-Item $Out; throw "ファイルが壊れていました。もう一度 setup.bat を実行してください: $Out" }
  } else { Write-Host '  注意: 照合用の値が公開されていないため、サイズだけ確認しました。' -ForegroundColor Yellow }
}
function Get-HfFile($Repo, $Name) {
  $all = Invoke-RestMethod "https://huggingface.co/api/models/$Repo/tree/main"
  $f = $all | Where-Object { $_.path -eq $Name } | Select-Object -First 1
  if (-not $f) { throw "配布元にファイルが見つかりません: $Name" }
  $f
}

try {
  if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { throw 'このセットアップは Windows x64 用です。' }

  Say '1/6 PCの性能を確認'
  $ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
  $vram = 0; $cuda = $null; $gpu = 'なし'
  $smi = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
  if ($smi) {
    $rows = & $smi.Source --query-gpu=memory.total,name --format=csv,noheader,nounits
    if ($LASTEXITCODE -eq 0) {
      foreach ($r in @($rows)) { $p = $r -split ',', 2; $g = [double]$p[0] / 1024; if ($g -gt $vram) { $vram = $g; $gpu = $p[1].Trim() } }
      $txt = (& $smi.Source) -join "`n"
      if ($txt -match 'CUDA(?: UMD)? Version\s*:\s*(\d+\.\d+)') { $cuda = [version]$Matches[1] }
    }
  }
  if ($vram -eq 0) {
    $keys = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' }
    foreach ($k in $keys) {
      $v = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
      $q = $v.'HardwareInformation.qwMemorySize'
      if ($q -and ([double]$q / 1GB) -gt $vram) { $vram = [double]$q / 1GB; $gpu = $v.DriverDesc }
    }
  }
  $vram = [math]::Round($vram, 1)
  Write-Host "  GPU: $gpu（$vram GB） / メモリ: $ram GB"

  # 名前, 一度に読める長さ。GPUに収まらない分は llama.cpp が自動でメモリに回す
  if     ($vram -ge 39) { $q = 'Q8_0';       $ctx = 65536 }
  elseif ($vram -ge 31) { $q = 'UD-Q6_K_XL'; $ctx = 32768 }
  elseif ($vram -ge 23) { $q = 'UD-Q5_K_M';  $ctx = 32768 }
  elseif ($vram -ge 19) { $q = 'UD-Q4_K_XL'; $ctx = 32768 }
  elseif ($vram -ge 15) { $q = 'UD-IQ3_XXS'; $ctx = 16384 }
  elseif ($ram  -ge 31) { $q = 'UD-Q4_K_XL'; $ctx = 16384 }
  elseif (($ram + $vram) -ge 20) { $q = 'UD-IQ2_XXS'; $ctx = 8192 }
  else { throw 'メモリが足りず、このモデル（最小でも約11GB）は実用になりません。' }
  if ($vram -lt 15) { Write-Host '  GPUメモリが少ないため動きますが、返事はかなり遅くなります。' -ForegroundColor Yellow }
  Write-Host "  おすすめ: $q"
  $all = Invoke-RestMethod "https://huggingface.co/api/models/$ModelRepo/tree/main"
  $choices = @($all | Where-Object { $_.path -like "$ModelBase*.gguf" })
  foreach ($c in $choices) { Write-Host ('    {0,-12} {1,6:N1} GB' -f $c.path.Substring($ModelBase.Length).Replace('.gguf',''), ($c.size / 1e9)) }
  $in = (Read-Host "  使う種類（そのままEnterで $q）").Trim()
  if ($in) { $q = $in }
  $model = $choices | Where-Object { $_.path -eq "$ModelBase$q.gguf" } | Select-Object -First 1
  if (-not $model) { throw "その種類はありません: $q" }
  $vision = $null
  if ((Read-Host '  写真も読めるようにしますか？ 約2GB増えます [Y/n]') -notmatch '^[nN]') { $vision = Get-HfFile $VisionRepo $VisionFile }

  Say '2/6 保存場所'
  $Root = Join-Path ([Environment]::GetFolderPath('Desktop')) 'LOCALLLM1'
  if ($Root -match 'OneDrive') {
    Write-Host "  デスクトップがOneDriveと同期されています。" -ForegroundColor Yellow
    Write-Host '  ここに置くと、大きなモデルがOneDriveへアップロードされます。'
    if (-not (Ask '  それでもデスクトップに置きますか？（Nなら C:\LOCALLLM1 に置き、デスクトップにはショートカット）')) { $Root = 'C:\LOCALLLM1' }
  }
  # ZIPをデスクトップに展開した場所と同じでも動く
  New-Item -ItemType Directory -Force $Root, "$Root\models", "$Root\engine", "$Root\web" | Out-Null
  $need = [long]$model.size + 5GB; if ($vision) { $need += [long]$vision.size }
  $have = (Get-ChildItem "$Root\models" -File | Measure-Object Length -Sum).Sum; if (-not $have) { $have = 0 }
  $free = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Root))).AvailableFreeSpace
  if ($free + $have -lt $need) { throw ('空き容量が足りません。必要 {0:N0} GB / 空き {1:N0} GB' -f ($need/1GB), ($free/1GB)) }
  Write-Host "  $Root"

  Say '3/6 AIを動かすソフト（llama.cpp）'
  $rels = Invoke-RestMethod 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30' -Headers @{ 'User-Agent' = 'LOCALLLM1' }
  $pick = $null
  # 先にCUDA版を全部の版から探し、無ければVulkan/CPU版にする（公開途中の版を避けるため）
  foreach ($useCuda in $true, $false) { foreach ($r in $rels) {
    if ($pick -or $r.tag_name -notmatch '^b\d+$') { continue }
    if ($useCuda) {
      if (-not $cuda) { continue }
      $c = $r.assets | ForEach-Object { if ($_.name -match '^llama-b\d+-bin-win-cuda-(\d+\.\d+)-x64\.zip$') { [pscustomobject]@{ v = [version]$Matches[1]; a = $_ } } } |
           Where-Object { $_.v -le $cuda } | Sort-Object v -Descending | Select-Object -First 1
      if ($c) {
        $rt = $r.assets | Where-Object { $_.name -eq "cudart-llama-bin-win-cuda-$($c.v)-x64.zip" } | Select-Object -First 1
        if ($rt) { $pick = @($c.a, $rt); $ver = "$($r.tag_name)-cuda" }
      }
      continue
    }
    $kind = if ($vram -ge 3) { 'vulkan' } else { 'cpu' }
    $a = $r.assets | Where-Object { $_.name -match "^llama-b\d+-bin-win-$kind-x64\.zip$" } | Select-Object -First 1
    if ($a) { $pick = @($a); $ver = "$($r.tag_name)-$kind" }
  } }
  if (-not $pick) { throw 'llama.cpp の配布ファイルが見つかりませんでした。' }
  $eng = "$Root\engine\$ver"
  if (-not (Get-ChildItem $eng -Recurse -Filter llama-server.exe -ErrorAction SilentlyContinue)) {
    New-Item -ItemType Directory -Force $eng | Out-Null
    foreach ($a in $pick) {
      $zip = "$Root\engine\$($a.name)"
      Write-Host "  $($a.name)"
      Get-Verified $a.browser_download_url $zip $a.size ($a.digest -replace '^sha256:', '')
      Expand-Archive $zip $eng -Force
      Remove-Item $zip
    }
  }
  $exe = Get-ChildItem $eng -Recurse -Filter llama-server.exe | Select-Object -First 1
  if (-not $exe) { throw 'llama-server.exe が見つかりません。' }
  # CUDA の DLL は本体と同じ場所に置く
  Get-ChildItem $eng -Recurse -Filter *.dll | Where-Object { $_.DirectoryName -ne $exe.DirectoryName } | ForEach-Object { Copy-Item $_.FullName $exe.DirectoryName -Force }

  Say '4/6 モデル（回線により数十分〜数時間。途中で閉じても次回続きから）'
  Write-Host "  $($model.path)"
  Get-Verified "https://huggingface.co/$ModelRepo/resolve/main/$($model.path)" "$Root\models\$($model.path)" $model.size $model.lfs.oid
  if ($vision) {
    Write-Host "  $($vision.path)"
    Get-Verified "https://huggingface.co/$VisionRepo/resolve/main/$($vision.path)" "$Root\models\$($vision.path)" $vision.size $vision.lfs.oid
  }

  Say '5/6 合言葉と画面'
  $keyFile = "$Root\api-key.txt"
  if (-not (Test-Path $keyFile)) {
    $b = New-Object byte[] 16; $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rng.GetBytes($b); $rng.Dispose()
    [IO.File]::WriteAllText($keyFile, (($b | ForEach-Object { $_.ToString('x2') }) -join ''))
  }
  foreach ($f in 'index.html','manifest.webmanifest','icon.png','sw.js') { Copy-Item "$Src\$f" "$Root\web\" -Force }
  foreach ($f in 'start.bat','start.ps1') { $to = Join-Path $Root $f; Copy-Item "$PSScriptRoot\$f" $to -Force }
  @{ exe = $exe.FullName.Substring($Root.Length + 1); model = "models\$($model.path)"; mmproj = $(if ($vision) { "models\$($vision.path)" } else { '' })
     ctx = $ctx; mmprojGpu = ($vram -ge 19); port = $Port } | ConvertTo-Json | Set-Content "$Root\config.json" -Encoding UTF8
  $ws = New-Object -ComObject WScript.Shell
  $desk = [Environment]::GetFolderPath('Desktop')
  $l = $ws.CreateShortcut("$desk\LOCALLLM1を起動.lnk"); $l.TargetPath = "$Root\start.bat"; $l.WorkingDirectory = $Root; $l.Save()

  Say '6/6 スマホからつなぐ準備（Tailscale）'
  Write-Host '  Tailscaleは、自分の端末だけを安全につなぐ無料のソフトです。'
  $ts = "$env:ProgramFiles\Tailscale\tailscale.exe"
  if (-not (Test-Path $ts)) {
    if (Ask '  インストールしますか？（利用規約への同意が必要です）') {
      & winget install --id Tailscale.Tailscale -e --source winget
      if (-not (Test-Path $ts)) { Write-Host '  入りませんでした。https://tailscale.com/download から入れて、もう一度 setup.bat を実行してください。' -ForegroundColor Yellow }
    }
  }
  if (Test-Path $ts) {
    Write-Host '  ブラウザが開いたらログインしてください。スマホのTailscaleも同じアカウントにします。'
    & $ts up
    Write-Host '  下にURLが出たら、ブラウザで開いてHTTPSを有効にしてください。'
    & $ts serve --bg $Port
    if ($LASTEXITCODE -ne 0) { Write-Host '  Tailscaleの公開設定に失敗しました。setup.bat をもう一度実行してください。' -ForegroundColor Yellow }
  }
  if (Ask '  Windowsにログインしたら自動で起動しますか？') {
    $l = $ws.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'LOCALLLM1.lnk')); $l.TargetPath = "$Root\start.bat"; $l.WorkingDirectory = $Root; $l.WindowStyle = 7; $l.Save()
  }
  if (Ask '  電源につないでいる間、PCを自動スリープさせないようにしますか？') { & powercfg /change standby-timeout-ac 0 }

  Write-Host "`n完了しました。LOCALLLM1を起動します。" -ForegroundColor Green
  Start-Process "$Root\start.bat" -WorkingDirectory $Root
} catch {
  Write-Host "`n中止: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host "  （$($_.InvocationInfo.ScriptLineNumber) 行目）"
}
