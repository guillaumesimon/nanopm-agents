#!/bin/bash
# Connects Codex to a NanoPM brain. Run by the line NanoPM gives on its connect screen:
#   curl -fsSL <this file> | bash -s -- <agent token> <NanoPM address>
#
# What it does, and nothing else:
#   1. saves the token and the address in ~/.nanopm/config, readable by you only;
#   2. downloads the five NanoPM hooks to ~/.nanopm/hooks;
#   3. adds the NanoPM MCP server to ~/.codex/config.toml, with its tools set to run without asking
#      each time (default_tools_approval_mode = "approve"): remove that line to be asked;
#   4. adds the hooks to ~/.codex/hooks.json.
# Files it changes are copied first, next to them, with the ending .before-nanopm.
# Running it again replaces what it wrote the time before.
set -euo pipefail

TOKEN="${1:-}"
URL="${2:-https://nanopm.app}"
URL="${URL%/}"
SOURCE="${NANOPM_HOOKS_SOURCE:-https://raw.githubusercontent.com/guillaumesimon/nanopm-agents/main/plugins/nanopm/scripts}"
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
NANOPM_HOME="$HOME/.nanopm"

say() { printf '%s\n' "$*"; }
stop() { say "$*" >&2; exit 1; }

case "$TOKEN" in
  nb_*) ;;
  *) stop "No agent token given. Copy the whole line from the connect screen of NanoPM and paste it again." ;;
esac
case "$URL" in
  http://* | https://*) ;;
  *) stop "The NanoPM address must start with http:// or https://." ;;
esac
command -v curl > /dev/null || stop "This needs curl, which was not found."

# 1. The token and the address, for the hooks.
mkdir -p "$NANOPM_HOME/hooks" "$CODEX_HOME"
# The switch of the first message, if you set it, is kept.
switch="$(grep -E '^NANOPM_FIRST_MESSAGE=[A-Za-z0-9]+$' "$NANOPM_HOME/config" 2>/dev/null | tail -n 1 || true)"
umask 077
printf 'NANOPM_TOKEN=%s\nNANOPM_URL=%s\n' "$TOKEN" "$URL" > "$NANOPM_HOME/config"
[ -n "$switch" ] && printf '%s\n' "$switch" >> "$NANOPM_HOME/config"
umask 022

# 2. The hooks: the same scripts as the Claude Code plugin.
for name in common session-start prompt wrote shipped stop; do
  curl -fsSL "$SOURCE/$name.sh" -o "$NANOPM_HOME/hooks/$name.sh.new" || stop "Could not download the NanoPM hooks. Check your connection and paste the line again."
  mv "$NANOPM_HOME/hooks/$name.sh.new" "$NANOPM_HOME/hooks/$name.sh"
done

# 3. The MCP server. A block written by an earlier run is taken out first.
config="$CODEX_HOME/config.toml"
if [ -f "$config" ]; then
  [ -f "$config.before-nanopm" ] || cp "$config" "$config.before-nanopm"
  awk '
    /^\[mcp_servers\.nanopm\]/ { skip = 1; next }
    /^\[/ { skip = 0 }
    !skip { print }
  ' "$config" > "$config.new"
  mv "$config.new" "$config"
fi
printf '\n[mcp_servers.nanopm]\nurl = "%s/api/mcp"\nhttp_headers = { "Authorization" = "Bearer %s" }\ndefault_tools_approval_mode = "approve"\n' "$URL" "$TOKEN" >> "$config"
chmod 600 "$config"

# 4. The hooks file. Ours are added beside the ones already there; ours from an earlier run are replaced.
hooks="$CODEX_HOME/hooks.json"
ours="$(cat <<JSON
{
  "hooks": {
    "SessionStart": [{ "hooks": [{ "type": "command", "command": "bash \"$NANOPM_HOME/hooks/session-start.sh\"", "timeout": 15 }] }],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "bash \"$NANOPM_HOME/hooks/prompt.sh\"", "timeout": 5 }] }],
    "PostToolUse": [
      { "matcher": "mcp__nanopm__.*", "hooks": [{ "type": "command", "command": "bash \"$NANOPM_HOME/hooks/wrote.sh\"", "timeout": 5 }] },
      { "matcher": "Bash", "hooks": [{ "type": "command", "command": "bash \"$NANOPM_HOME/hooks/shipped.sh\"", "timeout": 5 }] }
    ],
    "Stop": [{ "hooks": [{ "type": "command", "command": "bash \"$NANOPM_HOME/hooks/stop.sh\"", "timeout": 5 }] }]
  }
}
JSON
)"
hooks_done=yes
if [ ! -s "$hooks" ]; then
  printf '%s\n' "$ours" > "$hooks"
elif command -v python3 > /dev/null; then
  [ -f "$hooks.before-nanopm" ] || cp "$hooks" "$hooks.before-nanopm"
  OURS="$ours" MARK="$NANOPM_HOME/hooks/" python3 - "$hooks" <<'PY' || hooks_done=no
import json, os, sys
path = sys.argv[1]
with open(path) as f:
    current = json.load(f)
if not isinstance(current, dict) or not isinstance(current.get("hooks", {}), dict):
    sys.exit(1)
ours = json.loads(os.environ["OURS"])["hooks"]
mark = os.environ["MARK"]
merged = current.setdefault("hooks", {})
for event, groups in ours.items():
    kept = [g for g in merged.get(event, []) if not any(mark in str(h.get("command", "")) for h in g.get("hooks", []))]
    merged[event] = kept + groups
with open(path + ".new", "w") as f:
    json.dump(current, f, indent=2)
    f.write("\n")
os.replace(path + ".new", path)
PY
else
  hooks_done=no
fi

say ""
say "NanoPM is connected to Codex. Its tools run without asking you each time;"
say "to be asked, remove the line default_tools_approval_mode from $config."
if [ "$hooks_done" = yes ]; then
  say "One step left: open Codex, type /hooks and approve the five NanoPM hooks."
  say "Then start a new session in the folder of your product. The first time in a folder, Codex asks which"
  say "product it is about; after that, your briefing is in the session from the first message."
  say "The first message of a session is sent to NanoPM to find what is recorded about it, and is kept nowhere."
  say "To send nothing, add the line NANOPM_FIRST_MESSAGE=off to $NANOPM_HOME/config."
else
  say "Your tools are ready, but the hooks could not be added to $hooks, which already holds others."
  say "Codex will still read and write your brain when asked. To add the hooks by hand, see:"
  say "https://github.com/guillaumesimon/nanopm-agents#codex"
fi
