# Stage runbook — MCP Dev Summit Seoul, 13 Aug 2026

Grand Ballroom 2 + 3 · 15:45–17:10 · blocks of 30 / 30 / 25 min

---

## Before you walk on (do this 20 minutes early)

**Quit Xcode.** An open Xcode breaks `flutter run` at the attach step with an
unhelpful `Failed to get CONFIGURATION_BUILD_DIR`.

**Phone on the cable, unlocked, screen timeout off.** USB survives airplane
mode and venue Wi-Fi; wireless debugging does not.

**Terminal 1 — the schedule server:**
```bash
cd ~/Work/mcp_on_mobile_workshop/server && npm start
```
Check: `curl -s localhost:3000/health` → `{"ok":true}`

**Terminal 2 — the tunnel.** Do not skip this and do not restart it: on the
free tier the URL changes every launch, and changing it means rebuilding the
app. A LAN address is *not* an acceptable substitute — twice today the phone
and the laptop ended up on networks that could not see each other, and a guest
network isolates clients even when the subnet matches.
```bash
ngrok http 3000
```
Copy the https URL it prints.

**Terminal 3 — the app.** Run `main`; the `step-*` branches are for showing
diffs on the projector, not for running (a branch switch costs a ~47 s rebuild):
```bash
cd ~/Work/mcp_on_mobile_workshop && git checkout main && cd app
flutter run -d 00008150-0014794E0290C01C \
  --dart-define=MCP_URL=https://<subdomain>.ngrok-free.dev/mcp
```
Tap **Start agent**, wait for the chat to appear, then ask one throwaway
question so the model is warm. Do not skip this — first inference is slow.

**Terminal 4 — keep free** for block 3.

**Check the local port is yours.** The phone listens on 8080; the *laptop* side
of the forward must be a port nothing else wants. 8080 is the worst offender on
a dev machine — the Firebase Firestore emulator took it this morning and
answered Claude Code with a 404, which reads as "endpoint not found", not as a
collision. 8765 is the port on the slides:
```bash
lsof -nP -iTCP:8765 -sTCP:LISTEN   # must print nothing
```

**Screen:** phone mirrored beside the slides. The wire pane must be readable
from the back row.

---

## Block 1 — the map (15:45, 30 min)

Slides only. No devices touched.

Ends on `Both.` → one codebase → straight into block 2.

---

## Block 2 — the build (16:15, 30 min)

Slide: **the task** → slide: **Demo time** → switch the projector to the phone.

**1. Local skill, no MCP yet.** Type into the app:
> `Add lunch tomorrow at noon to my calendar`

The system calendar editor opens. **Point at the wire pane: still empty.**
That empty pane is the whole point — say so now, not later.

**2. Connect.** Tap the blue **Connect MCP** button.
Three frames appear: `initialize`, `notifications/initialized`, `tools/list`.
Walk them slowly; this is what the room came for.

**3. Remote only.**
> `When is the MCP on Mobile session?`

Answers 15:45, Grand Ballroom 2 + 3. A `tools/call` envelope lands in the pane.

**Optional and strong:** ask the room to name any session on the programme and
put *that* in instead. The schedule is the real one, scraped this morning.

**4. Both verbs in one turn.**
> `Remind me about the MCP on Mobile session`

`run_mcp` for the time, then `run_intent` for the calendar. Only the first
leaves a trace.

Back to slides: what crossed the wire → the 2 a.m. discovery bug → the audit →
`MCP needs one verb. This phone needs two.`

**If the model stalls or picks the wrong tool:** say it out loud, retry once
with a plainer sentence (`Look up when it is, then add it to my calendar`), and
move on. A 2B model missing once is on-thesis, not a failure.

---

## Block 3 — turn it around (16:45, 25 min)

**1. Start the phone's server.** Tap the wifi-tethering icon in the app bar.
Allow the iOS local-network prompt if it appears. The address banner appears.

**2. Terminal 4 — add the phone to a real MCP client, live:**
```bash
cd ~/Work/mcp_on_mobile_workshop
iproxy 8765:8080 &
claude mcp add --transport http phone http://127.0.0.1:8765/mcp
claude mcp list
```
`phone: http://127.0.0.1:8765/mcp (HTTP) - ✔ Connected`, sitting in the same
list as Sentry and MongoDB. **Let that sit on screen.**

**3. Ask a real client to call it.** New `claude` session in that directory:
> `What OS is my phone running, and how many cores does it have?`

Returns `ios 26.5.2`, 6 cores, locale `en_DE`, timezone `KST` — a German phone
standing in Seoul. Nothing a laptop could fabricate.

**4. The one that matters.** Ask it to create a calendar event on the phone.
The phone's own calendar editor opens, driven from the laptop, over MCP.
Watch the wire pane: the arrows point **inward** for the first time all day.

**Then name the price**, without demonstrating any of it:
- only while the app is in the foreground — the OS suspends it silently
- only over this cable — Wi-Fi failed this morning; the phone got 10.137.x
  while the laptop sat on 192.168.35.x, and venue guest networks isolate clients
- the address changed three times today
- authentication exists in the spec (OAuth 2.1, RFC 9728) but it is written for
  a deployed service with a stable HTTPS origin — a phone cannot publish
  `.well-known/oauth-protected-resource`, so in practice: none

**Land it:** the goal isn't a phone anyone can reach. It's your own agent
reaching your own device — and that is one command away today.

---

## Showing the code

The phone keeps running `main` the whole time. Show the steps as diffs in a
second terminal — nothing is rebuilt, nothing can break:

```bash
git diff step-1 step-2 -- app/lib        # the model, and one local skill
git diff step-2 step-3 -- app/lib        # a remote MCP server
git diff step-3 step-4 -- app/lib        # this phone becomes the server
```

`build()` is byte-identical on all four branches, so each diff is only the
connection being made. `git log --oneline main` is the four steps in order.

## Fallbacks

| If | Then |
|---|---|
| Phone server unreachable | `curl localhost:8765/health`; restart `iproxy 8765:8080` |
| `MCP endpoint not found` | something else owns the local port — `lsof -nP -iTCP:8765 -sTCP:LISTEN`, then forward through a different one |
| `flutter run` hangs on launch | Xcode is open. Quit it. |
| MCP connect hangs | 8-second timeout fires on its own; tap again |
| The tunnel died | `ngrok http 3000` again, then rebuild the app with the new URL — there is no way around the rebuild |
| Model invents a tool name | The session predates the connect — restart the app |
| Everything on the phone dies | `./call-phone.sh` still proves block 3 from the terminal |

## Numbers you may need

- Workshop: 15:45–17:10, Grand Ballroom 2 + 3, 85 minutes total
- Model: Gemma 4 E2B, 2.4 GB, `maxTokens` 4096, never below 1024
- Server: 62 real sessions, scraped from mcpseoul2026.sched.com this morning
- Spec version negotiated: `2025-11-25` — the official TS SDK's latest, even
  though `2026-07-28` went final 16 days ago
