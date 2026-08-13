#!/usr/bin/env bash
# Drive the phone's MCP server from the laptop, one step per keypress.
#
#   ./call-phone.sh              # over the USB cable (default, no network at all)
#   ./call-phone.sh 192.168.1.42 # over Wi-Fi, if both are really on one subnet
#
# USB mode uses iproxy (libimobiledevice) to forward a local port to the phone
# over usbmux. It does not care what network anyone is on, it survives airplane
# mode, and it cannot be broken by a venue's client isolation — which is why it
# is the default. Wi-Fi mode is kept because on stage the point is that a phone
# *can* be reached, and a LAN address makes that more obvious than localhost.

set -uo pipefail

PORT=8080
IP="${1:-}"

blue()  { printf '\033[1;34m%s\033[0m\n' "$1"; }
grey()  { printf '\033[0;90m%s\033[0m\n' "$1"; }
pause() { grey ""; read -rsn1 -p "$(grey '   ↵ next')" _; printf '\r%*s\r' 20 ''; }

if [ -z "$IP" ]; then
  command -v iproxy >/dev/null || { echo "iproxy not found — brew install libimobiledevice"; exit 1; }
  pkill -f "iproxy $PORT:$PORT" 2>/dev/null
  iproxy "$PORT:$PORT" >/dev/null 2>&1 &
  IPROXY_PID=$!
  trap 'kill $IPROXY_PID 2>/dev/null' EXIT
  sleep 1
  HOST="127.0.0.1"
  VIA="over the USB cable"
else
  HOST="$IP"
  VIA="over Wi-Fi"
fi

URL="http://$HOST:$PORT/mcp"

post() { # $1 = label, $2 = json
  blue "→ $1"
  grey "$2"
  printf '\n'
  curl -s -X POST "$URL" -H 'Content-Type: application/json' -d "$2" \
    | python3 -m json.tool 2>/dev/null || echo "(empty body)"
  printf '\n'
}

clear
blue "the phone is the server — $VIA"
grey "$URL"
printf '\n'

grey "sanity check"
curl -s -m 5 "http://$HOST:$PORT/health" && printf '\n' || {
  echo "unreachable — is the server switched on in the app?"; exit 1; }
pause

post "initialize" \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"laptop","version":"1.0.0"}}}'
pause

post "notifications/initialized" \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}'
pause

post "tools/list" \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
pause

blue "→ tools/call — watch the phone, not the terminal"
post "create_calendar_event" \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"create_calendar_event","arguments":{"title":"Coffee with the workshop","day_offset":0,"hour":18,"minute":0,"duration_minutes":30}}}'
