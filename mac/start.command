#!/bin/bash
# LOCALLLM1 起動（この窓を閉じるとAIも止まる）
cd "$(dirname "$0")" || exit 1
. ./config.sh
KEY=$(cat api-key.txt)
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale; export TAILSCALE_BE_CLI=1
PC=''
if [ -x $TS ]; then PC=$($TS status --json 2>/dev/null | awk -F'"' '$2=="DNSName"{print tolower($4);exit}'); PC=${PC%.}; fi
L="http://127.0.0.1:$PORT"; URL="$L/#key=$KEY&pc=$PC"
if curl -s -o /dev/null -m 3 "$L/health"; then echo 'すでに起動しています。'; open "$URL"; exit 0; fi

set -- -m "$MODEL" -c "$CTX" -np 1 --jinja --host 127.0.0.1 --port "$PORT" --path web --api-key-file api-key.txt \
  --cors-origins https://satoshibjj.github.io --cors-headers Authorization,Content-Type $SAMP
if [ "${SLEEP:-0}" -gt 0 ]; then set -- "$@" --sleep-idle-seconds "$SLEEP"; fi
if [ -n "$MMPROJ" ]; then set -- "$@" --mmproj "$MMPROJ"; fi
echo 'AIを読み込んでいます。この窓を閉じるとAIも止まります。'
"./$EXE" "$@" & P=$!
I=''
if [ -s python-path.txt ]; then
  LOCALLLM1_ROOT="$PWD" PORT=$PORT IMG_PORT=${IPORT:-18081} IMG_WAIT=$(( ${SLEEP:-0} > 0 ? SLEEP + 15 : 0 )) "$(cat python-path.txt)" imgserver.py & I=$!
fi
trap 'kill $P $I 2>/dev/null' EXIT HUP INT TERM
command -v caffeinate >/dev/null && caffeinate -is -w $P &
READY=0
for i in $(seq 450); do
  kill -0 $P 2>/dev/null || break
  if curl -sf -o /dev/null -m 3 "$L/health"; then READY=1; break; fi
  sleep 2
done
if [ $READY = 1 ]; then
  curl -sf -o /dev/null -m 10 "$L/" || { [ -n "$PC" ] && URL="https://satoshibjj.github.io/LOCALLLM1/#key=$KEY&pc=$PC"; }
  printf '\n準備できました。スマホ用アドレス: %s\n' "${PC:-（Tailscale未設定）}"
  open "$URL"
fi
wait $P; C=$?
printf '\nAIが停止しました（コード %s）。上の文字をそのまま送ってもらえれば原因を調べます。\n' "$C"
