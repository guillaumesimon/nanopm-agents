#!/bin/bash
# UserPromptSubmit: once per session, asks NanoPM what is recorded about the first real message, and prints
# it for the agent. What this prints is added to the context of that message.
# Only the text of the message leaves the machine: no path, no session id. NanoPM looks it up and keeps
# nothing of it. NANOPM_FIRST_MESSAGE=off turns this hook off.
# It never fails and never speaks of a failure: a first message must not be slowed or broken by NanoPM.
INPUT="$(cat)"
. "$(dirname "$0")/common.sh"

[ "$NANOPM_FIRST_MESSAGE" = off ] && exit 0
[ -n "$NANOPM_TOKEN" ] || exit 0
product="$(folder_product)"
[ "$product" = none ] && exit 0
# Only in a session that has a brain behind it: the briefing loaded when it started.
on="$(session_file)"
[ -n "$on" ] && [ -e "$on" ] || exit 0
asked="$(asked_file)"
[ -n "$asked" ] || exit 0
[ -e "$asked" ] && exit 0

# The message, still escaped as JSON, as it is in the hook input: it goes back into JSON untouched.
raw="$(printf '%s' "$INPUT" | LC_ALL=C sed -nE 's/.*"prompt"[[:space:]]*:[[:space:]]*"((\\.|[^"\\])*)".*/\1/p' | head -n 1)"
# A greeting or a slash command is not a task: the shot is kept for the next message.
# Counted in bytes, so a short task in Chinese or Japanese is not taken for a greeting.
bytes="$(printf '%s' "$raw" | LC_ALL=C wc -c)"
[ "$bytes" -ge 20 ] || exit 0
case "$raw" in /*) exit 0 ;; esac
# A long paste is cut at 8,000 bytes. The cut must not leave half a character (iconv drops it) nor half an
# escape: the backslashes and the start of a \uXXXX at the very end go, which costs a few characters at most.
if [ "$bytes" -gt 8000 ]; then
  raw="$(printf '%s' "$raw" | LC_ALL=C head -c 8000 | iconv -c -f UTF-8 -t UTF-8 2>/dev/null | LC_ALL=C sed -E 's/\\*(u[0-9a-fA-F]{0,4})?$//')"
  [ -n "$raw" ] || exit 0
fi
answer="$(printf '{"prompt":"%s"}' "$raw" | curl -sS --max-time 4 -X POST -H "Content-Type: application/json" -H "Authorization: Bearer $NANOPM_TOKEN" ${product:+-H "X-NanoPM-Product: $product"} --data-binary @- -w '\n%{http_code}' "$NANOPM_URL/api/mcp/related" 2>/dev/null)"
status="${answer##*$'\n'}"
body="${answer%$'\n'*}"
# The shot is used once NanoPM has answered, with entries or with none. A message it never got leaves it.
case "$status" in 200 | 204) : > "$asked" ;; esac
[ "$status" = 200 ] && [ -n "$body" ] && printf '%s\n' "$body"
exit 0
