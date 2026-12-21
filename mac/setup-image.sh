#!/bin/bash
# 画像生成の準備。setup.sh から呼ばれる（say/die/fetch/hfinfo は setup.sh のもの）
set -eo pipefail
ROOT=$1
IMG="$ROOT/models/sd-turbo-q8_0.gguf"; SDDIR="$ROOT/engine/sd-e4c50f1"

[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || die "画像生成には macOS 15 以降が必要です（いまは $(sw_vers -productVersion)）。「システム設定 → 一般 → ソフトウェアアップデート」のあと、同じコマンドをもう一度実行してください。"

PY=''
for p in "$(command -v python3 || true)" "$HOME/miniconda3/bin/python3" "$HOME/anaconda3/bin/python3" "$HOME/miniforge3/bin/python3" /opt/anaconda3/bin/python3 /opt/miniconda3/bin/python3 /opt/homebrew/bin/python3 /usr/bin/python3; do
  [ -x "$p" ] || continue
  # /usr/bin/python3 は開発ツールが無いと中身が空
  if [ "$p" = /usr/bin/python3 ] && ! xcode-select -p >/dev/null 2>&1; then continue; fi
  if "$p" -c 'import sys;sys.exit(sys.version_info<(3,8))' 2>/dev/null; then PY=$p; break; fi
done
[ -n "$PY" ] || die 'Python 3.8以降が見つかりません。'

if [ ! -x "$SDDIR/sd" ]; then
  echo '  画像を作るソフト（stable-diffusion.cpp）'
  fetch https://github.com/leejet/stable-diffusion.cpp/releases/download/master-387-e4c50f1/sd-master-e4c50f1-bin-Darwin-macOS-15.7.2-arm64.zip \
    "$ROOT/engine/sd.zip" 17731723 b37864dcb21254d3dc61523dbf2481587a47e9e0c8855c6a4e95886e7e9b763d
  mkdir -p "$SDDIR"; unzip -qo "$ROOT/engine/sd.zip" -d "$SDDIR"; chmod +x "$SDDIR/sd"; rm "$ROOT/engine/sd.zip"
fi
if [ ! -s "$IMG" ]; then
  SRC="$ROOT/models/sd_turbo.safetensors"; TMP="$ROOT/models/tmp-sd-turbo.gguf"
  hfinfo stabilityai/sd-turbo sd_turbo.safetensors
  HAVE=0; for f in "$SRC" "$SRC.part"; do if [ -f "$f" ]; then HAVE=$(( $(bytes "$f") / 1024 )); fi; done
  NEED=$(( HF_SIZE / 1024 + 4194304 )); FREE=$(df -Pk "$ROOT" | awk 'NR==2{print $4}')
  [ $((FREE + HAVE)) -ge $NEED ] || die "画像生成には空き容量が $((NEED/1048576))GB 必要です（空き $((FREE/1048576))GB）。"
  echo '  画像モデル SD-Turbo（約5GB。小さく変換したあと元ファイルは消します）'
  fetch https://huggingface.co/stabilityai/sd-turbo/resolve/main/sd_turbo.safetensors "$SRC" "$HF_SIZE" "$HF_SHA"
  echo '  8GBのMac用に小さく変換中（数分）...'
  rm -f "$TMP"
  (cd "$SDDIR" && DYLD_LIBRARY_PATH="$SDDIR" ./sd -M convert -m "$SRC" -o "$TMP" --type q8_0) > "$ROOT/convert.log" 2>&1 || { tail -15 "$ROOT/convert.log"; die '画像モデルの変換に失敗しました。'; }
  [ -s "$TMP" ] || { tail -15 "$ROOT/convert.log"; die '画像モデルの変換に失敗しました。'; }
  mv "$TMP" "$IMG"; rm -f "$SRC" "$ROOT/convert.log"
fi
printf '%s' "$PY" > "$ROOT/python-path.txt"
echo '  画像生成の準備ができました。'
