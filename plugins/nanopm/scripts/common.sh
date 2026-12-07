# Shared by the hooks. Sourced, never run.
# The token and the address come, in this order, from the options of the Claude Code plugin, from the
# environment (a plugin loaded with --plugin-dir), or from ~/.nanopm/config, which the installer for
# clients without plugin options (Codex) writes.
if [ -z "${CLAUDE_PLUGIN_OPTION_NANOPM_TOKEN:-}${NANOPM_TOKEN:-}" ] && [ -r "$HOME/.nanopm/config" ]; then
  . "$HOME/.nanopm/config"
  NANOPM_STATE_DEFAULT="$HOME/.nanopm/state"
fi
NANOPM_TOKEN="${CLAUDE_PLUGIN_OPTION_NANOPM_TOKEN:-${NANOPM_TOKEN:-}}"
NANOPM_URL="${CLAUDE_PLUGIN_OPTION_NANOPM_URL:-${NANOPM_URL:-https://nanopm.app}}"
NANOPM_URL="${NANOPM_URL%/}"
# "off": the first message of a session is not sent to NanoPM (prompt.sh). Off wins wherever it is said, the
# option of the plugin or the environment, and however it is written (off, false, no, 0).
first_message=on
for said in "${CLAUDE_PLUGIN_OPTION_NANOPM_FIRST_MESSAGE:-}" "${NANOPM_FIRST_MESSAGE:-}"; do
  case "$(printf '%s' "$said" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')" in
    off | false | no | 0) first_message=off ;;
  esac
done
NANOPM_FIRST_MESSAGE="$first_message"
# How many turns in a row without a write before Claude is asked what to record.
NANOPM_REMIND_EVERY="${NANOPM_REMIND_EVERY:-5}"
NANOPM_STATE="${CLAUDE_PLUGIN_DATA:-${NANOPM_STATE_DEFAULT:-${TMPDIR:-/tmp}/nanopm-plugin}}"

# The value of a string field of the hook input, which is JSON on stdin. Empty when absent.
field() {
  printf '%s' "$INPUT" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n 1
}

# Where the turns of this session without a write are counted. Empty when the session is unknown.
turns_file() {
  local session
  session="$(field session_id | tr -cd 'A-Za-z0-9_-')"
  [ -n "$session" ] || return 0
  mkdir -p "$NANOPM_STATE" 2>/dev/null || return 0
  printf '%s/%s.turns' "$NANOPM_STATE" "$session"
}

# The product of the folder the session runs in: the value of product= in the nearest .nanopm file, from the
# folder of the session up to the root. Empty when there is none or it is not an id. "none" when the person
# said the folder is about no product. An agent bound to one product by its token needs no file.
folder_product() {
  local dir value
  dir="$(field cwd)"
  [ -d "$dir" ] || dir="$PWD"
  while [ -n "$dir" ]; do
    # A regular file only: ~/.nanopm is a folder, where the Codex installer keeps the token.
    if [ -f "$dir/.nanopm" ]; then
      value="$(sed -n 's/^[[:space:]]*product[[:space:]]*=[[:space:]]*\([A-Za-z0-9-]*\)[[:space:]]*$/\1/p' "$dir/.nanopm" 2>/dev/null | head -n 1)"
      case "$value" in
        none) printf 'none' ;;
        [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-*) [ "${#value}" -eq 36 ] && printf '%s' "$value" ;;
      esac
      return 0
    fi
    [ "$dir" = "/" ] && break
    dir="$(dirname "$dir")"
  done
  return 0
}

# Marks this session as one that has a brain behind it: the stop hook only speaks in those.
session_file() {
  local session
  session="$(field session_id | tr -cd 'A-Za-z0-9_-')"
  [ -n "$session" ] || return 0
  mkdir -p "$NANOPM_STATE" 2>/dev/null || return 0
  printf '%s/%s.on' "$NANOPM_STATE" "$session"
}

# Marks that this session already asked what relates to its first message: it asks once.
asked_file() {
  local session
  session="$(field session_id | tr -cd 'A-Za-z0-9_-')"
  [ -n "$session" ] || return 0
  mkdir -p "$NANOPM_STATE" 2>/dev/null || return 0
  printf '%s/%s.asked' "$NANOPM_STATE" "$session"
}
