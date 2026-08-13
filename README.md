# Step 3 — connect a remote MCP server

Now half the tool list lives somewhere else, and the model cannot tell.

```bash
cd server && npm install && npm start        # :3000, POST /mcp
```

```bash
cd app
flutter run --dart-define=MCP_URL=http://$(ipconfig getifaddr en0):3000/mcp
```

`en0` is Wi-Fi on a Mac. If that prints nothing, find the live interface with
`ifconfig | grep "inet " | grep -v 127.0.0.1`. On a conference network, guest
Wi-Fi usually blocks client-to-client traffic — tunnel out with `ngrok http
3000` and use the https URL instead.

**Start agent** → **Connect MCP**. Three frames appear in the wire pane:
`initialize`, `notifications/initialized`, `tools/list`. Then ask:

> When is the MCP on Mobile session?

A `tools/call` envelope crosses the wire. Then ask for both at once:

> Remind me about the MCP on Mobile session

`run_mcp` for the time, `run_intent` for the calendar — and only the first one
leaves a trace.

## What this step added

| | |
|---|---|
| `lib/mcp.dart` | `mcpToolAsSkill()` — **the exhibit.** No `McpTool → Skill` converter exists in the SDK or the agent package. The single flat list the model reads is not a property of the protocol; it is this function. |
| `lib/bootstrap.dart` | `+ mcpExecutor` — one line. Without it the model can *discover* a remote tool but has no verb that runs one. |
| `server/` | a stock MCP server, official TypeScript SDK, Streamable HTTP. Deliberately boring: nothing in it knows the client is a phone. |
| `connectMcp()` | connects, merges the tools into the same registry — then **rebuilds the session** |

That rebuild is not optional. `AgentSession.fromModel` calls
`registry.discoveryString()` once and bakes the result into the system prompt.
Tools added afterwards are invisible: the model knows the `run_mcp` verb exists
and will invent a plausible tool name to use it with.

## Next

`git checkout step-4` — turn the arrows around.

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
