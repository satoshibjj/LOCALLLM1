#!/bin/bash
# LOCALLLM1 セットアップ（Mac・Appleシリコン用）
set -eo pipefail
MODEL_REPO=Kujirachan/Muse-Glimmer-1.5-30B-CHiPS-Abliterated-GGUF
MODEL_BASE=Muse-Glimmer-1.5-30B-CHiPS-Abliterated-
VISION_REPO=unsloth/Muse-Glimmer-1.5-30B-GGUF
VISION_FILE=mmproj-Muse-Glimmer-1.5-30B-Q8_0.gguf
APP=https://github.com/satoshibjj/LOCALLLM1/archive/refs/heads/main.tar.gz
PORT=18080
IPORT=18081

say(){ printf '\n\033[36m== %s\033[0m\n' "$1"; }
die(){ printf '\n\033[31m中止: %s\033[0m\n' "$1"; exit 1; }
trap 'printf "\n\033[31m途中で止まりました（%s 行目）。画面の文字をそのまま送ってください。\033[0m\n" "$LINENO"' ERR
ask(){ local a; read -r -p "$1 [y/N] " a || true; [[ "$a" == [yY]* ]]; }
bytes(){ wc -c < "$1" | tr -d ' '; }
sha(){ shasum -a 256 "$1" | cut -d' ' -f1; }
# 使い方: fetch URL 保存先 サイズ SHA256
fetch(){
  if ! { [ -f "$2" ] && [ "$(bytes "$2")" = "$3" ]; }; then
    if [ -f "$2.part" ] && [ "$(bytes "$2.part")" -gt "$3" ]; then rm "$2.part"; fi
    if ! { [ -f "$2.part" ] && [ "$(bytes "$2.part")" = "$3" ]; }; then
      curl -L --fail --retry 10 --retry-delay 5 -C - -o "$2.part" "$1" || die 'ダウンロードが切れました。同じコマンドをもう一度実行すると続きから再開します。'
    fi
    mv "$2.part" "$2"
  fi
  echo '  壊れていないか確認中...'
  [ "$(sha "$2")" = "$4" ] || { rm "$2"; die 'ファイルが壊れていました。同じコマンドをもう一度実行してください。'; }
}
# Hugging Face の配布サイズとSHA256を HF_SIZE / HF_SHA に入れる
hfinfo(){
  local h; h=$(curl -fsSI "https://huggingface.co/$1/resolve/main/$2" | tr -d '\r') || die "配布元にファイルが見つかりません: $2"
  HF_SIZE=$(printf '%s\n' "$h" | awk 'tolower($1)=="x-linked-size:"{print $2;exit}')
  HF_SHA=$(printf '%s\n' "$h" | awk 'tolower($1)=="x-linked-etag:"{gsub(/"/,"",$2);print $2;exit}')
  [[ "$HF_SIZE" =~ ^[0-9]+$ && "$HF_SHA" =~ ^[0-9a-f]{64}$ ]] || die '配布元からファイル情報を読めませんでした。'
}

export -f say die bytes sha fetch hfinfo

say '1/6 Macの性能を確認'
[ "$(uname -s)" = Darwin ] || die 'これはMac用です。'
[ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || die 'Intel版のMacでは、このモデルは遅すぎて実用になりません。'
RAM=$(( $(sysctl -n hw.memsize) / 1073741824 ))
echo "  $(sysctl -n machdep.cpu.brand_string) / メモリ ${RAM}GB"
SAMP='--temp 1.0 --top-p 0.95 --top-k 64 --min-p 0'
if   [ $RAM -ge 48 ]; then Q=Q8_0;       CTX=32768
elif [ $RAM -ge 36 ]; then Q=UD-Q5_K_XL; CTX=32768
elif [ $RAM -ge 32 ]; then Q=UD-Q4_K_XL; CTX=32768
elif [ $RAM -ge 24 ]; then Q=UD-Q3_K_XL; CTX=16384
elif [ $RAM -ge 8 ];  then
  # 30Bが載らないMacでは、軽い4Bの改変版を使う
  MODEL_REPO=mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF; VISION_REPO=$MODEL_REPO
  MODEL_BASE=Huihui-Qwen3.5-4B-abliterated.; VISION_FILE=Huihui-Qwen3.5-4B-abliterated.mmproj-Q8_0.gguf
  Q=Q4_K_M; CTX=16384; SAMP='--temp 0.7 --top-p 0.8 --top-k 20 --min-p 0 --presence-penalty 1.5'
else die "メモリ${RAM}GBでは足りません（最低8GB）。何もダウンロードしていません。"; fi
VIS=1
echo "  使うモデル: $MODEL_BASE$Q"
if [ $VIS = 1 ]; then read -r -p '  写真も読めるようにしますか？ 0.5〜2GB増えます [Y/n] ' a || true; if [[ "$a" == [nN]* ]]; then VIS=0; fi; fi

IMG=1; read -r -p '  画像生成も入れますか？ 約5GBダウンロードし、変換後は約2GBになります [Y/n] ' a || true; if [[ "$a" == [nN]* ]]; then IMG=0; fi
# 画像を作る前に文章AIをメモリから降ろすまでの秒数（0=降ろさない）
SLEEP=0; if [ $IMG = 1 ]; then if [ $RAM -lt 16 ]; then SLEEP=20; elif [ $RAM -lt 48 ]; then SLEEP=40; fi; fi

say '2/6 保存場所'
ROOT="$HOME/Desktop/LOCALLLM1"
if [ -e "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Desktop" ]; then
  echo '  デスクトップがiCloudと同期されているようです。'
  echo '  ここに置くと、大きなモデルがiCloudへアップロードされます。'
  if ! ask '  それでもデスクトップに置きますか？（Nならホームに置きます）'; then ROOT="$HOME/LOCALLLM1"; fi
fi
MODEL="$MODEL_BASE$Q.gguf"
hfinfo "$MODEL_REPO" "$MODEL"; MS=$HF_SIZE; MH=$HF_SHA
if [ $VIS = 1 ]; then hfinfo "$VISION_REPO" "$VISION_FILE"; VS=$HF_SIZE; VH=$HF_SHA; else VS=0; fi
mkdir -p "$ROOT/models" "$ROOT/engine" "$ROOT/web"
NEED=$(( (MS + VS) / 1024 + 5242880 )); HAVE=$(du -sk "$ROOT/models" | cut -f1); FREE=$(df -Pk "$ROOT" | awk 'NR==2{print $4}')
[ $((FREE + HAVE)) -ge $NEED ] || die "空き容量が足りません。必要 $((NEED/1048576))GB / 空き $((FREE/1048576))GB"
echo "  $ROOT"

say '3/6 AIを動かすソフト（llama.cpp）'
REL=$(curl -fsSL 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30' |
  awk -F'"' '$2=="size"{s=$3;gsub(/[^0-9]/,"",s)} $2=="digest"{d=$4} $2=="browser_download_url"{if(!f && $4 ~ /\/b[0-9]+\/llama-b[0-9]+-bin-macos-arm64\.(tar\.gz|zip)$/){print $4,s,d;f=1} s="";d=""}')
read -r EURL ESIZE EDIG <<< "$REL"
[ -n "$EDIG" ] || die 'llama.cpp の配布ファイルが見つかりませんでした。'
ENAME=${EURL##*/}; EDIR="engine/${ENAME%%-bin-*}"
if [ -z "$(find "$ROOT/$EDIR" -name llama-server -type f 2>/dev/null | head -1)" ]; then
  echo "  $ENAME"
  fetch "$EURL" "$ROOT/engine/$ENAME" "$ESIZE" "${EDIG#sha256:}"
  mkdir -p "$ROOT/$EDIR"
  case "$ENAME" in *.zip) unzip -qo "$ROOT/engine/$ENAME" -d "$ROOT/$EDIR";; *) tar -xzf "$ROOT/engine/$ENAME" -C "$ROOT/$EDIR";; esac
  rm "$ROOT/engine/$ENAME"
fi
EXE=$(find "$ROOT/$EDIR" -name llama-server -type f | head -1); [ -n "$EXE" ] || die 'llama-server が見つかりません。'
chmod +x "$EXE"

say '4/6 モデル（回線により数分〜数時間。途中で閉じても続きから）'
echo "  $MODEL"
fetch "https://huggingface.co/$MODEL_REPO/resolve/main/$MODEL" "$ROOT/models/$MODEL" "$MS" "$MH"
if [ $VIS = 1 ]; then echo "  $VISION_FILE"; fetch "https://huggingface.co/$VISION_REPO/resolve/main/$VISION_FILE" "$ROOT/models/$VISION_FILE" "$VS" "$VH"; fi

say '5/6 合言葉と画面'
TMP=$(mktemp -d); curl -fsSL "$APP" | tar -xz -C "$TMP" --strip-components 1
for f in index.html manifest.webmanifest icon.png sw.js; do cp "$TMP/$f" "$ROOT/web/"; done
cp "$TMP/mac/start.command" "$TMP/mac/imgserver.py" "$ROOT/"; chmod +x "$ROOT/start.command"
if [ ! -s "$ROOT/api-key.txt" ]; then (umask 077; od -An -N16 -tx1 /dev/urandom | tr -d ' \n' > "$ROOT/api-key.txt"); fi
{ echo "EXE='${EXE#"$ROOT"/}'"; echo "MODEL='models/$MODEL'"; if [ $VIS = 1 ]; then echo "MMPROJ='models/$VISION_FILE'"; else echo "MMPROJ=''"; fi; echo "CTX=$CTX"; echo "SAMP='$SAMP'"; echo "PORT=$PORT"; echo "IPORT=$IPORT"; echo "SLEEP=$SLEEP"; } > "$ROOT/config.sh"
if [ "$ROOT" != "$HOME/Desktop/LOCALLLM1" ] && [ ! -e "$HOME/Desktop/LOCALLLM1" ]; then ln -s "$ROOT" "$HOME/Desktop/LOCALLLM1"; fi

if [ $IMG = 1 ]; then
  say '画像生成'
  # 失敗しても文章AIのほうは使えるように先へ進む
  bash "$TMP/mac/setup-image.sh" "$ROOT" || echo '  画像生成だけ準備できませんでした。上の文字を送ってください。文章のAIはこのまま使えます。'
else rm -f "$ROOT/python-path.txt"; fi
rm -r "$TMP"

say '6/6 スマホからつなぐ準備（Tailscale）'
echo '  Tailscaleは、自分の端末だけを安全につなぐソフトです（個人利用は無料）。'
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale; export TAILSCALE_BE_CLI=1
if [ ! -x $TS ]; then
  echo '  ダウンロードページを開きます。入れて、起動して、ログインしてください。'
  open https://tailscale.com/download/mac || true
  read -r -p '  終わったらEnter（あとでやる場合もEnter） ' a || true
fi
if [ -x $TS ]; then
  $TS up || true
  echo '  下にURLが出たら、ブラウザで開いてHTTPSを有効にしてください。'
  { $TS serve --bg $PORT && $TS serve --bg --https=8443 $IPORT; } || echo '  Tailscaleの設定がまだです。ログインしてから、同じコマンドをもう一度実行してください。'
else echo '  Tailscaleが未設定です。Macだけで使えます。スマホで使うときは同じコマンドをもう一度実行してください。'; fi

printf '\n\033[32m完了しました。LOCALLLM1を起動します。\033[0m\n'
open "$ROOT/start.command"
