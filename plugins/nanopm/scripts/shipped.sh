#!/bin/bash
# PostToolUse, on the shell tool: when a command the agent ran ships something (a push to the production branch,
# a deploy to production, a published release or package), asks the agent to record the release in NanoPM.
# It reads the command, never runs it, and makes no request: the agent writes the release with remember, from
# what the session changed. The agent judges whether it reached users: a push to main may deploy to staging only.
INPUT="$(cat)"
. "$(dirname "$0")/common.sh"

[ -n "$NANOPM_TOKEN" ] || exit 0
# Only where there is a brain behind the session, as for the stop hook.
product="$(folder_product)"
[ "$product" = none ] && exit 0
on="$(session_file)"
[ -n "$product" ] || { [ -n "$on" ] && [ -e "$on" ]; } || exit 0

# The command: the string "command" of tool_input. JSON escapes are kept, except \n, \t and \", which matter
# to split the command into its parts.
input="$(printf '%s' "$INPUT" | tr '\n\r' '  ')"
rest="${input#*\"tool_input\"}"
[ "$rest" = "$input" ] && exit 0
rest="${rest#*\"command\"}"
command="$(printf '%s' "$rest" | sed -E -n 's/^[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p')"
[ -n "$command" ] || exit 0
command="$(printf '%s' "$command" | sed -E 's/\\[nt]/;/g; s/\\"/"/g')"

# What the command printed, to leave out what failed or changed nothing.
response="${input#*\"tool_response\"}"
[ "$response" = "$input" ] && response=""
case "$response" in
  *'"interrupted":true'* | *'"interrupted": true'*) exit 0 ;;
esac
if printf '%s' "$response" | grep -Eq '"(exit_code|exitCode)"[[:space:]]*:[[:space:]]*[1-9]|Exit code:? [1-9]'; then exit 0; fi

# The branches whose push ships. Others can be added with NANOPM_RELEASE_BRANCHES, separated by spaces.
branches="main master production prod release live ${NANOPM_RELEASE_BRANCHES:-}"
is_release_branch() {
  local b
  for b in $branches; do [ "$1" = "$b" ] && return 0; done
  return 1
}

# The current branch of the folder of the session, for a push that names none.
current_branch() {
  local dir
  dir="$(field cwd)"
  [ -d "$dir" ] || dir="$PWD"
  git -C "$dir" symbolic-ref --quiet --short HEAD 2>/dev/null
}

# What one part of the command ships, or nothing.
shipped_by() {
  local words=() w i refspec dest rest_words=() dry=no
  # Quotes are dropped: the words are matched, never run.
  read -r -a words <<< "$(printf '%s' "$1" | tr -d "\"'")"
  # Leading assignments (FOO=1 git push) and wrappers that run the rest.
  while [ "${#words[@]}" -gt 0 ]; do
    case "${words[0]}" in
      *=* | sudo | env | command | time | npx | bunx) words=("${words[@]:1}") ;;
      *) break ;;
    esac
  done
  [ "${#words[@]}" -gt 0 ] || return 0
  for w in "${words[@]}"; do
    case "$w" in --dry-run | -n | --dryrun | --dry) dry=yes ;; esac
  done
  case "${words[0]##*/}" in
    git)
      # git [-C dir] push [options] [remote] [refspec...]
      i=1
      while [ "$i" -lt "${#words[@]}" ]; do
        case "${words[$i]}" in
          -C | -c) i=$((i + 2)) ;;
          -*) i=$((i + 1)) ;;
          *) break ;;
        esac
      done
      [ "${words[$i]:-}" = push ] || return 0
      [ "$dry" = yes ] && return 0
      for w in "${words[@]:$((i + 1))}"; do
        case "$w" in
          -d | --delete) return 0 ;;
          --tags | --follow-tags) printf 'a push of tags' ; return 0 ;;
          -*) ;;
          *) rest_words+=("$w") ;;
        esac
      done
      # The first word left is the remote, the others are refspecs.
      if [ "${#rest_words[@]}" -le 1 ]; then
        dest="$(current_branch)"
        is_release_branch "$dest" && printf 'a push to %s' "$dest"
        return 0
      fi
      for refspec in "${rest_words[@]:1}"; do
        refspec="${refspec#+}"
        dest="${refspec##*:}"
        dest="${dest#refs/heads/}"
        [ "$dest" = HEAD ] && dest="$(current_branch)"
        case "$dest" in
          refs/tags/* | v[0-9]*) printf 'a push of the tag %s' "${dest#refs/tags/}" ; return 0 ;;
        esac
        is_release_branch "$dest" && { printf 'a push to %s' "$dest"; return 0; }
      done
      ;;
    gh)
      case "${words[1]:-} ${words[2]:-}" in
        "release create") printf 'a GitHub release' ;;
        "pr merge") printf 'a merged pull request' ;;
      esac
      ;;
    vercel)
      for w in "${words[@]:1}"; do
        case "$w" in --prod | --production | promote) printf 'a deploy to production on Vercel'; return 0 ;; esac
      done
      ;;
    netlify)
      [ "${words[1]:-}" = deploy ] || return 0
      for w in "${words[@]:2}"; do
        case "$w" in --prod | --prod=true) printf 'a deploy to production on Netlify'; return 0 ;; esac
      done
      ;;
    fly | flyctl) [ "${words[1]:-}" = deploy ] && printf 'a deploy on Fly' ;;
    firebase) [ "${words[1]:-}" = deploy ] && printf 'a deploy on Firebase' ;;
    wrangler) case "${words[1]:-}" in deploy | publish) printf 'a deploy on Cloudflare' ;; esac ;;
    railway) [ "${words[1]:-}" = up ] && printf 'a deploy on Railway' ;;
    eas) case "${words[1]:-}" in submit) printf 'an app submitted to a store' ;; esac ;;
    npm | pnpm | yarn | bun)
      [ "$dry" = yes ] && return 0
      case "${words[1]:-} ${words[2]:-}" in
        "publish "* | "npm publish") printf 'a published package' ;;
        "run deploy" | "run release" | "run publish") printf 'a release script' ;;
      esac
      ;;
    cargo | poetry | uv | twine | gem)
      [ "$dry" = yes ] && return 0
      case "${words[1]:-}" in publish | upload | push) printf 'a published package' ;; esac
      ;;
    make)
      for w in "${words[@]:1}"; do
        case "$w" in deploy | release | publish) printf 'a release script'; return 0 ;; esac
      done
      ;;
  esac
  return 0
}

what=""
while IFS= read -r part; do
  what="$(shipped_by "$part")"
  [ -n "$what" ] && break
done <<< "$(parts="${command//&&/;}"; parts="${parts//||/;}"; parts="${parts//|/;}"; printf '%s' "$parts" | tr ';' '\n')"
[ -n "$what" ] || exit 0
# Only plain words go into the message: it is written into JSON as it is.
what="$(printf '%s' "$what" | tr -cd 'A-Za-z0-9 ./_-')"

# A push that sent nothing, or failed, shipped nothing. Codex gives the output alone, without the exit code.
case "$what" in
  "a push"*) printf '%s' "$response" | grep -Eq 'Everything up-to-date|failed to push some refs|\[rejected\]|\[remote rejected\]|fatal: ' && exit 0 ;;
esac

message="NanoPM: that command was ${what}. If it reached your users (production, a published release or package, a store), record the release now with remember, kind release: one entry with the date, what changed for users in plain words, and the version, tag or commit. Take what changed from this session and the commits since the last release; the changelog or release notes of the project, when there are some, say it best. If it did not reach users (a staging branch, a preview, a test), or you already recorded this release, record nothing and do not mention this."
printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"%s"}}\n' "$message"
exit 0
