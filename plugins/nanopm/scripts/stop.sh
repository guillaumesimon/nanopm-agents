#!/bin/bash
# Stop: after several turns in a row without a write to the brain, asks Claude once whether the session
# produced something worth keeping. Claude answers by writing, or by stopping: it is never asked twice in a row.
INPUT="$(cat)"
. "$(dirname "$0")/common.sh"

[ -n "$NANOPM_TOKEN" ] || exit 0
# Only where there is a brain behind the session: the briefing loaded when it started, or the folder was
# linked to a product since. Never in a folder that is about no product.
product="$(folder_product)"
[ "$product" = none ] && exit 0
on="$(session_file)"
[ -n "$product" ] || { [ -n "$on" ] && [ -e "$on" ]; } || exit 0
# Claude is already continuing because of this hook: let it stop.
case "$INPUT" in *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;; esac

file="$(turns_file)"
[ -n "$file" ] || exit 0
turns="$(cat "$file" 2>/dev/null)"
case "$turns" in '' | *[!0-9]*) turns=0 ;; esac
turns=$((turns + 1))

if [ "$turns" -lt "$NANOPM_REMIND_EVERY" ]; then
  echo "$turns" > "$file"
  exit 0
fi

echo 0 > "$file"
cat <<'JSON'
{"decision":"block","reason":"NanoPM check, before you stop. Since the last write to the brain, did this session produce something that is not in NanoPM yet: a decision, a commitment, a goal or a topic that opened or closed, a lesson, a release, or a fact about the person, the team or the product? If yes, tell NanoPM now with remember, one thing per call; when it answers with choices, pick one with resolve. If nothing is worth keeping, stop without writing and without mentioning this check: never record for the sake of it."}
JSON
exit 0
