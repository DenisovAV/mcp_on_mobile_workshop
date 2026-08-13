# Step 4 — the phone becomes the server

Every arrow so far pointed out of the device. This one points in.

```bash
cd app && flutter run
```

Tap the **wifi-tethering** icon in the app bar. Allow the local-network prompt.
An address appears in a banner across the top.

Then, from a laptop with the phone on a USB cable:

```bash
iproxy 8080:8080 &                     # brew install libimobiledevice
claude mcp add --transport http phone http://127.0.0.1:8080/mcp
claude mcp list
```

```
phone   http://127.0.0.1:8080/mcp   ✔ Connected
```

Sitting in the same list as every other MCP server you have. Ask a real client:

> What OS is my phone running, and how many cores does it have?

No cable? `./call-phone.sh <phone-ip>` drives the same server over Wi-Fi, one
JSON-RPC frame per keypress. USB is the default because it survives airplane
mode and cannot be broken by a venue that isolates its Wi-Fi clients.

## What this step added

| | |
|---|---|
| `lib/phone_server.dart` | `PhoneMcpHandler` — pure JSON-RPC dispatch, no sockets, fully unit-testable. `PhoneMcpServer` — a `dart:io` `HttpServer` bound to `anyIPv4:8080`. Three tools: `get_device_time`, `get_device_info`, `create_calendar_event`. |
| `togglePhoneServer()` | binds and unbinds. A toggle, not a one-way button — a presenter re-runs this. |
| `call-phone.sh` | the same conversation from a terminal, paced by keypress |

Inbound frames are logged as `received`, so the wire pane shows arrows pointing
the other way for the first time.

## What it costs

- **Foreground only.** Background the app and iOS suspends the process. The
  server disappears with no error on either side.
- **This network, or this cable.** No discovery, no mDNS, nothing stable to
  reconnect to. The address changes with every network the phone joins.
- **No authentication.** MCP *has* an authorization spec — OAuth 2.1, RFC 9728
  protected-resource metadata — but it is written for a deployed service with a
  stable HTTPS origin that can publish a well-known document. A phone cannot be
  one, so this server ships with none. Do not put it on the open internet.

## Next

`git checkout main` — same code, plus the stage runbook.

## The branches

Each branch adds exactly one connection. `build()` is byte-identical on all
four, so `git diff step-N step-N+1` shows only the wiring.

| Branch | Connects | New files |
|---|---|---|
| `step-1` | nothing — the shell, three stubbed handlers | the whole UI |
| `step-2` | the model, and one local skill | `model.dart`, `assets/skills/…` |
| `step-3` | a remote MCP server | `mcp.dart`, `server/` |
| `step-4` | this phone *becoming* a server | `phone_server.dart` |
| `main` | everything, plus the stage runbook | — |

`history` keeps the real development log, bugs and all. The step branches are a
teaching cut of the same code: each one is the *fixed* version, so nothing on a
step branch is a bug you have to discover live.

## Prerequisites

- **Flutter ≥ 3.44** and a **real device** — Android or iOS. A simulator has no
  real airplane mode, and the web target is unsupported (browser LLM runtimes
  do not reliably emit tool calls).
- **8 GB RAM or more** on the device.
- **Download the model in advance — 2.4 GB, not on conference Wi-Fi:**
  [`litert-community/gemma-4-E2B-it-litert-lm`](https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm).
  Apache-2.0, no HuggingFace token needed. The app installs it on first run if
  it is missing.
