#!/usr/bin/env bash
# Put the phone's MCP server on the public internet, and show what that took.
#
#   ./expose-phone.sh
#
# The chain, which is the whole point:
#
#   phone  --USB-->  this laptop  --outbound-->  ngrok relay  <--  the internet
#
# The phone never becomes reachable. It is dragged onto the network by two
# machines that are, and the second one lives in somebody else's datacenter.
# Leave this running; Ctrl-C tears both halves down.

set -uo pipefail
PORT=8080

blue() { printf '\033[1;34m%s\033[0m\n' "$1"; }
grey() { printf '\033[0;90m%s\033[0m\n' "$1"; }
big()  { printf '\033[1;32m%s\033[0m\n' "$1"; }

command -v iproxy >/dev/null || { echo "iproxy not found — brew install libimobiledevice"; exit 1; }
command -v ngrok  >/dev/null || { echo "ngrok not found"; exit 1; }

pkill -f "iproxy $PORT:$PORT" 2>/dev/null
pkill -f "ngrok http $PORT"   2>/dev/null
sleep 1

iproxy "$PORT:$PORT" >/dev/null 2>&1 &
IPROXY_PID=$!
ngrok http "$PORT" --log stdout >/tmp/ngrok-phone.log 2>&1 &
NGROK_PID=$!
trap 'kill $IPROXY_PID $NGROK_PID 2>/dev/null' EXIT

grey "bringing up the cable and the relay…"
URL=""
for _ in $(seq 1 20); do
  URL=$(curl -s -m 2 http://127.0.0.1:4040/api/tunnels 2>/dev/null \
        | python3 -c "import sys,json;print(json.load(sys.stdin)['tunnels'][0]['public_url'])" 2>/dev/null)
  [ -n "$URL" ] && break
  sleep 1
done
[ -z "$URL" ] && { echo "the relay never came up — see /tmp/ngrok-phone.log"; exit 1; }

if ! curl -s -m 8 "$URL/health" >/dev/null; then
  echo "the tunnel is up but the phone is not answering — switch the server on in the app"
  exit 1
fi

clear
blue "the phone, from anywhere on earth:"
printf '\n'
big  "  $URL/mcp"
printf '\n'
grey "  phone --USB--> this laptop --outbound--> relay <-- the internet"
grey "  the phone did not become reachable. it was carried."
printf '\n'
blue "anyone in this room can run:"
grey "  curl -s $URL/mcp -H 'Content-Type: application/json' \\"
grey "    -d '{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}'"
printf '\n'
grey "Ctrl-C to take it back off the internet."
while true; do sleep 3600; done
