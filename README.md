# MCP on Mobile — workshop starter

An on-device agent whose tool list is half in-process and half remote MCP.

The point of the session is the boundary between those halves: discovery looks
identical for both, invocation does not.

```
app/      Flutter app — model, agent loop, skill registry, JSON-RPC wire pane
server/   a stock MCP server (official TypeScript SDK, Streamable HTTP)
```

## The branches

Each branch adds exactly one connection. `build()` is byte-identical on all
four, so `git diff step-N step-N+1` shows only the wiring — never layout noise.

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

## Before the session

- **Flutter ≥ 3.44**, and a **real device** — Android or iOS. A simulator has no
  real airplane mode, and the web target is unsupported (browser LLM runtimes do
  not reliably emit tool calls, so the agent loop is disabled there).
- **8 GB RAM or more** on the device.
- **Download the model in advance — 2.4 GB, do not do this on conference Wi-Fi:**
  [`litert-community/gemma-4-E2B-it-litert-lm`](https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm).
  Apache-2.0, so no HuggingFace token is needed. The app installs it on first
  run if it is missing.

## Running it

**1. The server**

```bash
cd server
npm install
npm start          # listens on :3000, POST /mcp
```

**2. The app — same Wi-Fi**

Do not look the address up by hand; it changes every time you join a different
network. Substitute it in the command instead, and the same line keeps working:

```bash
cd app
flutter run --dart-define=MCP_URL=http://$(ipconfig getifaddr en0):3000/mcp
```

`en0` is Wi-Fi on a Mac. If that prints nothing (Ethernet, or an unusual
interface), find the active one with:

```bash
ifconfig | grep "inet " | grep -v 127.0.0.1
```

**3. The app — on a conference network**

Guest Wi-Fi usually blocks client-to-client traffic, so the LAN address will not
work no matter how correct it is. Tunnel out instead:

```bash
ngrok http 3000               # then use the https URL it prints
```

```bash
cd app
flutter run --dart-define=MCP_URL=https://<subdomain>.ngrok-free.app/mcp
```

> A phone whose address changes with every network it joins, reachable only by
> calling out to a relay — that is the subject of the workshop, arriving early.

Then: **Start agent** → ask something that uses the local skill → **Connect MCP**
→ ask something only the server can answer.

## Troubleshooting

**`Failed to get CONFIGURATION_BUILD_DIR` / hangs at "Installing and launching"**
— **close Xcode.** Flutter drives Xcode to attach the debugger, and an open
session blocks it. You do not need Xcode for this workshop at all.

**iOS build fails in `jni_flutter` (`'JObject' isn't a type`)** — `path_provider_android`
2.3.x pulls `jni` + `jni_flutter`, and that pair does not compile. Its Dart code
lands in the kernel snapshot on *every* platform, so it breaks the iOS build too.
`pubspec.yaml` pins `path_provider_android: 2.2.17`, the last release before the
jni dependency — keep the override if you run `pub upgrade`.

**`Failed to create conversation`** — the native cause is logged at verbose
level. `bootstrap.dart` already sets `FlutterGemma.logLevel = GemmaLogLevel.verbose`;
look for `[LiteRtLmFfi/native] === BEGIN native log`.

**Generation dies with `DYNAMIC_UPDATE_SLICE` / `executor.cc:734`** — `maxTokens`
went below 1024. Every `.litertlm` bakes `kv_cache_max_len = 1024`; never go
under it. See `lib/model.dart`.

**The model calls an intent that "doesn't exist"** — it passed the *skill* name
where the *intent* name belongs. That is why the local skill in
`assets/skills/` is named `create_calendar_event`, identical to the intent it
fires: with a hyphenated name the model confuses the two.

## Where to look in the code

| File | Why it matters |
|---|---|
| `app/lib/mcp.dart` | `mcpToolAsSkill()` — **the exhibit.** No `McpTool → Skill` converter exists in the SDK or the agent package. The single flat list the model reads is not a property of the protocol; it is this function. |
| `app/lib/wire/` | records every JSON-RPC frame and renders it. A local skill call leaves it empty — an in-process tool never crosses a transport. |
| `app/lib/bootstrap.dart` | registers the executors. Without `mcpExecutor` the model can *discover* a remote tool but has no verb that runs one. |
| `server/src/index.ts` | deliberately boring. Nothing in it knows the client is a phone. |
