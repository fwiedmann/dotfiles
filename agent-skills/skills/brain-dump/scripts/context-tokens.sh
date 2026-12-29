#!/usr/bin/env bash
# Prints the number of context tokens the current Claude Code session uses.
# Reads the last model reply in the session transcript. Exits 1 when there is none.
set -euo pipefail

session="${CLAUDE_CODE_SESSION_ID:-}"
if [[ -z "${session}" ]]; then
  echo "context-tokens: CLAUDE_CODE_SESSION_ID is not set" >&2
  exit 1
fi

shopt -s nullglob
transcripts=("${CLAUDE_CONFIG_DIR:-${HOME}/.claude}"/projects/*/"${session}.jsonl")
if [[ ${#transcripts[@]} -eq 0 ]]; then
  echo "context-tokens: no transcript for session ${session}" >&2
  exit 1
fi

# Claude Code may still be writing the last line, so skip lines that do not parse.
tokens="$(jq --raw-input --null-input '
  last(
    inputs | fromjson? | objects
    | select(.type == "assistant" and (.isSidechain | not))
    | .message.usage // empty
    | (.input_tokens // 0) + (.cache_read_input_tokens // 0)
      + (.cache_creation_input_tokens // 0) + (.output_tokens // 0)
    | select(. > 0)
  ) // empty
' "${transcripts[0]}")"

if [[ -z "${tokens}" ]]; then
  echo "context-tokens: no token usage in ${transcripts[0]}" >&2
  exit 1
fi
echo "${tokens}"
