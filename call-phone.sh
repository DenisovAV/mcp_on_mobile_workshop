#!/usr/bin/env bash
# Drive the phone's MCP server from the laptop, one step per keypress.
#
#   ./call-phone.sh 192.168.1.42
#
# Each step pauses first, so the room can read the frame before the next one
# appears. Ctrl-C to stop.

set -uo pipefail
IP="${1:-}"
[ -z "$IP" ] && { echo "usage: $0 <phone-ip>"; exit 1; }
URL="http://$IP:8080/mcp"

blue()  { printf '\033[1;34m%s\033[0m\n' "$1"; }
grey()  { printf '\033[0;90m%s\033[0m\n' "$1"; }
pause() { grey ""; read -rsn1 -p "$(grey '   ↵ next')" _; printf '\r%*s\r' 20 ''; }

post() { # $1 = label, $2 = json
  blue "→ $1"
  grey "$2"
  printf '\n'
  curl -s -X POST "$URL" -H 'Content-Type: application/json' -d "$2" \
    | python3 -m json.tool 2>/dev/null || echo "(empty body)"
  printf '\n'
}

clear
blue "the phone is the server:  $URL"
printf '\n'

grey "sanity check"
curl -s -m 3 "http://$IP:8080/health" && printf '\n' || { echo "unreachable"; exit 1; }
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

blue "→ tools/call  — watch the phone, not the terminal"
post "create_calendar_event" \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"create_calendar_event","arguments":{"title":"Coffee with the workshop","day_offset":0,"hour":18,"minute":0,"duration_minutes":30}}}'
