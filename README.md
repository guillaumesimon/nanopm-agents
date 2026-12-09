# NanoPM for Claude Code and Codex

Connects Claude Code, and Codex, to your NanoPM brain, and makes the two moments that matter happen without relying on Claude to think of them.

- **When a session starts**, a short briefing is put in Claude's context. It opens on the product: what it is, its vision, the goals in progress. Then what has not been updated for a while, who you are in two lines, and an index of everything else that is recorded.
- **With your first message**, NanoPM is asked what is recorded about it, and up to five entries that relate to the task come with it: a decision, an open topic, a belief. Once per session.
- **When the work moves to a new subject**, Claude asks for it by name.
- **When Claude ships something**, it is asked to record the release: a push to the production branch, a version tag, a merged pull request, a deploy to production, a published package or GitHub release. It writes the date, what changed for users and the version or commit. If the work did not reach users (a staging branch, a preview), it records nothing.
- **Before Claude stops**, after five turns in a row without a write to the brain, it is asked once whether the session produced something worth keeping: a decision, a commitment, a lesson. It records it, or stops without a word.
- **In between**, Claude has the NanoPM tools: search, read, write, replace and confirm entries.

You install it once for the machine. Each folder then says which of your products it is about.

## Install

In Claude Code:

```
/plugin marketplace add guillaumesimon/nanopm-agents
/plugin install nanopm@nanopm
```

Claude Code then asks for two options:

- **NanoPM agent token.** In NanoPM, open Settings, then Agents, then Connect an agent. The token starts with `nb_` and is shown once. Claude Code keeps it in secure storage.
- **NanoPM address.** Leave the default.

To change them later: `/plugin`, then nanopm.

If you had connected Claude Code to NanoPM by hand before, remove that MCP server (`claude mcp remove nanopm`): the plugin brings its own.

## One folder, one product

The token is for your account. The product comes from the folder a session runs in: a file named `.nanopm` at its root, with one line.

```
product=<the id of the product>
```

You do not have to write it. The first time a session starts in a folder without one, Claude lists your products and asks which one the folder is about, or none, then writes the file. A folder inside a linked folder is linked too.

- `product=none` marks a folder that is about no product. NanoPM stays silent there: no briefing, no reminder before Claude stops, no call.
- The id works for every member of its workspace. Commit `.nanopm` only in a repository shared with members of that workspace; otherwise keep it out of version control.
- To move a folder to another product, change the line or delete the file.

A token made before version 0.2.0 is bound to one product and ignores the folder. In NanoPM, open Settings, then Agents, choose Reconnect and paste the new line.

## Codex

The same hooks work in Codex. NanoPM gives you one line on its connect screen (Settings, Agents, Connect an agent, Codex). It runs `codex/install.sh` from this repository, which:

- saves your token in `~/.nanopm/config`, readable by you only;
- downloads the five hooks to `~/.nanopm/hooks`;
- adds the NanoPM MCP server to `~/.codex/config.toml`, with its tools set to run without asking each time (remove the line `default_tools_approval_mode` to be asked);
- adds the hooks to `~/.codex/hooks.json`, beside the ones you already have.

The files it changes are copied first, with the ending `.before-nanopm`. Then open Codex, type `/hooks` and approve the five NanoPM hooks: Codex does not run a hook you have not reviewed.

To add the hooks by hand, point `SessionStart`, `UserPromptSubmit`, `PostToolUse` (matcher `mcp__nanopm__.*`), `PostToolUse` (matcher `Bash`) and `Stop` at `session-start.sh`, `prompt.sh`, `wrote.sh`, `shipped.sh` and `stop.sh` in `~/.nanopm/hooks`.

In Codex the switch for the first message is a line in `~/.nanopm/config`: `NANOPM_FIRST_MESSAGE=off`.

## What it sends

The plugin calls your NanoPM brain and nothing else. The session-start hook makes one request for the briefing, with your token and the id of the product of the folder; in a folder marked `product=none` it makes none. The stop hook makes no request: it counts turns in a file on your machine, in the plugin's data folder. The release hook makes none either: it reads the command Claude ran and what it printed, on your machine.

One part of your conversation leaves your machine through the plugin: the first message of a session, cut to 8,000 bytes, sent to your NanoPM once to find what is recorded about it. No file path and no session id goes with it. NanoPM looks it up and keeps nothing of it: it is not stored, not logged and not sent to analytics. With meaning search on, its first 2,000 characters go to the embedding provider NanoPM names, which retains nothing. A message of a few words (under 20 bytes) or a slash command is not sent; the next message is. If NanoPM cannot be reached, the next message is tried too.

To send nothing, set the option **First message** of the plugin to `off` (`/plugin`, then nanopm), or set `NANOPM_FIRST_MESSAGE=off`. Off wins wherever it is said. The briefing still loads, and Claude can still search by itself.

## Options

| Environment variable | Default | What it does |
|---|---|---|
| `NANOPM_FIRST_MESSAGE` | `on` | `off`: the first message of a session is not sent to NanoPM |
| `NANOPM_REMIND_EVERY` | `5` | Turns in a row without a write before Claude is asked what to record |
| `NANOPM_RELEASE_BRANCHES` | | More branches whose push is a release, separated by spaces, beside `main`, `master`, `production`, `prod`, `release` and `live` |
| `NANOPM_TOKEN`, `NANOPM_URL` | | Used by the hooks when the plugin's options are not set, as with `claude --plugin-dir` |

## How it works

| File | Role |
|---|---|
| `.mcp.json` | The NanoPM MCP server, with your token |
| `hooks/hooks.json` | Which script runs on which event |
| `scripts/common.sh` | Shared by the hooks: the token, and the product of the folder read from `.nanopm` |
| `scripts/session-start.sh` | `SessionStart`: fetches the briefing of the product of the folder and prints it for Claude |
| `scripts/prompt.sh` | `UserPromptSubmit`: once per session, asks what is recorded about the first message and prints it for Claude |
| `scripts/wrote.sh` | `PostToolUse` on NanoPM tools: telling NanoPM something (`remember`, `resolve`, `confirm_entries`) starts the count of turns again |
| `scripts/shipped.sh` | `PostToolUse` on the shell tool: when a command ships something, asks Claude to record the release |
| `scripts/stop.sh` | `Stop`: asks what to record when the count reaches the limit |

The hooks need `bash` and `curl`.
