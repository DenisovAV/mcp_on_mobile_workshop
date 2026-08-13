# Step 1 — the shell

The layout is finished. Nothing is connected.

```bash
cd app && flutter run
```

You get the screen the whole workshop runs on:

- **chat area** on top — empty, because there is no model yet
- **wire pane** below — live, and empty. Every JSON-RPC frame that crosses HTTP
  will land here. The tap is installed before there is anything to tap, and the
  emptiness through step 2 is a measurement, not an omission.
- **Start agent** button, **Connect MCP** button, **wifi-tethering** toggle —
  all three on screen, all three stubbed.

Tap any of them and it tells you which step wires it up.

## What is already real

| File | |
|---|---|
| `lib/wire/wire_log.dart` | the sink — a `ChangeNotifier` holding frames |
| `lib/wire/wire_pane.dart` | renders them, readable from the back of a room |
| `lib/wire/logging_http_client.dart` | an `http.Client` decorator that copies every request and response into the log |
| `lib/bootstrap.dart` | registers the engine and two verbs: `run_skill`, `run_intent` |
| `lib/workshop_screen.dart` | the layout, and three stubs |

`flutter test` — 3 files, all green.

## Next

`git checkout step-2` — the model, and one skill that lives in this app.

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
