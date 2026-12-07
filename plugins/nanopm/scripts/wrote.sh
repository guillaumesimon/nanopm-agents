#!/bin/bash
# PostToolUse, on the tools of the nanopm MCP server: telling NanoPM something starts the count of turns again,
# so Claude is not asked what to record right after it did. The hook cannot see whether a remember saved, found
# a duplicate or answered with choices: in each case the agent did its part.
INPUT="$(cat)"
. "$(dirname "$0")/common.sh"

case "$(field tool_name)" in
  *nanopm*__remember | *nanopm*__resolve | *nanopm*__confirm_entries)
    file="$(turns_file)"
    [ -n "$file" ] && echo 0 > "$file"
    ;;
esac
exit 0
