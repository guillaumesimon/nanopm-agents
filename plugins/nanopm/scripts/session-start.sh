#!/bin/bash
# SessionStart: puts the NanoPM briefing in Claude's context, so the session starts from the brain
# whether or not Claude thinks of asking for it. What this prints is added to the context.
# The product is the one of the folder (.nanopm). In a folder marked as having none, nothing is fetched.
INPUT="$(cat)"
. "$(dirname "$0")/common.sh"

if [ -z "$NANOPM_TOKEN" ]; then
  echo "NanoPM is installed but has no agent token. Tell the person once: connect this agent again from NanoPM (Settings, Agents, Connect an agent) and paste the line it gives."
  exit 0
fi

product="$(folder_product)"
if [ "$product" = none ]; then
  echo "NanoPM: this folder is marked as being about no product (.nanopm). Do not call the NanoPM tools here, unless the person asks to link the folder to a product."
  exit 0
fi

# The body, then the status on a last line of its own.
answer="$(curl -sS --max-time 10 -w '\n%{http_code}' -H "Authorization: Bearer $NANOPM_TOKEN" ${product:+-H "X-NanoPM-Product: $product"} "$NANOPM_URL/api/mcp/briefing" 2>/dev/null)"
status="${answer##*$'\n'}"
body="${answer%$'\n'*}"

if [ "$status" = 200 ] && [ -n "$body" ]; then
  printf '%s\n' "$body"
  on="$(session_file)"
  [ -n "$on" ] && : > "$on"
elif [ "$status" = 409 ] && [ -n "$body" ]; then
  # The folder is linked to no product, or to one this account does not have: the answer says what to ask the person.
  printf '%s\n' "$body"
else
  echo "The NanoPM briefing could not be fetched when this session started (NanoPM unreachable, or the token was refused). Call the get_briefing tool of the nanopm MCP server before anything else${product:+, with product set to $product}. If it fails too, tell the person."
fi
exit 0
