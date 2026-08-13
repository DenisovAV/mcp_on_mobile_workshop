# Step 2 — connect the model

The agent now runs on the device. The wire pane is still empty, and that is the
point of this step.

```bash
cd app && flutter run
```

**Start agent** → the model loads → ask:

> Add lunch tomorrow at noon to my calendar

The system calendar editor opens. **Look at the wire pane: nothing.** An
in-process tool call never crosses a transport, so there is nothing to record.

## What this step added

| | |
|---|---|
| `lib/model.dart` | Gemma 4 E2B — 2.4 GB, apache-2.0. `maxTokens` never below 1024: every `.litertlm` bakes `kv_cache_max_len = 1024` and a smaller value underflows the native KV-cache resize. |
| `assets/skills/create_calendar_event/SKILL.md` | one skill, as a markdown file with frontmatter — a flat `name: description` line for discovery, full instructions loaded only on demand |
| `start()` | loads the model, parses the skill, builds the session |

The skill is named `create_calendar_event`, identical to the intent it fires.
With a hyphenated name the model kept passing the *skill* name where the
*intent* name belongs, and the executor rejected it.

## Next

`git checkout step-3` — a tool that is not on this device.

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
