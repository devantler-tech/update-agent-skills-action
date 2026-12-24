#!/usr/bin/env bash
# Name every installed skill whose folder is gone at its source.
#
# `gh skill update --all` says such a skill is up to date, so it would stop getting updates without
# anyone noticing. A skill counts as gone only when both the source's default branch and its latest
# release answer "not found" while the repository itself can be read. Any other answer is a warning on
# stderr that the skill could not be checked. Skills without a source are left out, and so are pinned
# skills unless the run releases pins.
#
# Usage: find-orphaned-skills.sh <dir> [--unpin]
#   --unpin  also check pinned skills
#   Prints one skill directory per line. Never changes a file.
set -euo pipefail

dir=${1:?usage: find-orphaned-skills.sh <dir> [--unpin]}
unpin=${2:-}
answer=$(mktemp)
trap 'rm -f "$answer"' EXIT

# Prints found, gone or unknown for one API path; the answer's body is left in $answer.
look_up() {
  local error
  if error=$(gh api "$1" 2>&1 >"$answer"); then
    echo found
  elif [[ "$error" == *"(HTTP 404)"* ]]; then
    echo gone
  else
    echo unknown
  fi
}

# Prints one metadata value from the front matter only: the body is free text.
metadata() { # <SKILL.md> <key>
  awk -v key="$2:" '
    NR == 1 && $1 != "---" { exit }
    NR > 1 && $1 == "---" { exit }
    $1 == key { sub(/^[^:]*:[[:space:]]*/, ""); gsub(/["\047\r]/, ""); print; exit }
  ' "$1"
}

state_of() { # <owner/repo> <path>
  local state tag
  state=$(look_up "repos/$1/contents/$2/SKILL.md")
  if [[ "$state" != gone ]]; then
    echo "$state"
    return
  fi
  if [[ "$(look_up "repos/$1")" != found ]]; then
    echo unknown
    return
  fi
  state=$(look_up "repos/$1/releases/latest")
  if [[ "$state" != found ]]; then
    echo "$state"
    return
  fi
  tag=$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$answer")
  if [[ ! "$tag" =~ ^[A-Za-z0-9._/@+-]+$ ]]; then
    echo unknown
    return
  fi
  look_up "repos/$1/contents/$2/SKILL.md?ref=${tag//+/%2B}"
}

find "$dir" -name .git -prune -o -type f -name SKILL.md -print0 | sort -z | while IFS= read -r -d '' file; do
  repo=$(metadata "$file" github-repo)
  path=$(metadata "$file" github-path)
  path=${path%/SKILL.md}
  if [[ -z "$repo" || -z "$path" ]]; then continue; fi
  if [[ "$unpin" != --unpin && -n "$(metadata "$file" github-pinned)" ]]; then continue; fi
  repo=${repo#https://github.com/}
  repo=${repo%.git}
  skill=${file%/SKILL.md}
  state=unknown
  # The values come from the skill file, so only plain names may become part of a request.
  if [[ "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "$path" =~ ^[A-Za-z0-9._/-]+$ && "/$path/" != */../* ]]; then
    state=$(state_of "$repo" "$path")
  fi
  case "$state" in
    gone) printf '%s\n' "${skill//$'\n'/ }" ;;
    unknown) printf '%s\n' "::warning::Could not check whether the source of ${skill//$'\n'/ } still has it." >&2 ;;
  esac
done
