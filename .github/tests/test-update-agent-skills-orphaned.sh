#!/usr/bin/env bash
# find-orphaned-skills.sh names every unpinned skill whose folder is gone at its source, and never
# reports one it could not check. `gh` is a stub, so the answers below are the whole network.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$repo_root/find-orphaned-skills.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# The stub logs each request and answers from the file named after it; no file means HTTP 404.
mkdir -p "$work/bin" "$work/answers"
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
request="${2//[\/?=]/_}"
echo "$2" >>"$WORK/requests"
if [[ -f "$WORK/answers/$request" ]]; then
  cat "$WORK/answers/$request"
  exit 0
fi
if [[ -f "$WORK/answers/$request.error" ]]; then
  cat "$WORK/answers/$request.error" >&2
  exit 1
fi
echo 'gh: Not Found (HTTP 404)' >&2
exit 1
STUB
chmod +x "$work/bin/gh"
answer() { printf '%s\n' "$2" >"$work/answers/${1//[\/?=]/_}"; }

skill() { # <name> <github-path> [extra metadata line]
  mkdir -p "$work/skills/$1"
  printf -- '---\nname: %s\nmetadata:\n  github-repo: https://github.com/owner/source\n  github-path: %s\n%s---\ngithub-path: body/text\n' \
    "$1" "$2" "${3:+  $3$'\n'}" >"$work/skills/$1/SKILL.md"
}
run() {
  : >"$work/requests"
  PATH="$work/bin:$PATH" WORK="$work" bash "$script" "$work/skills" "$@" >"$work/out" 2>"$work/err" ||
    fail "the check must not fail the run: $(cat "$work/err")"
}

answer repos/owner/source '{}'
answer repos/owner/source/releases/latest '{"name":"Two","tag_name":"v2","draft":false}'
skill present skills/present
answer repos/owner/source/contents/skills/present/SKILL.md '{}'
skill moved skills/moved
skill released skills/released
answer 'repos/owner/source/contents/skills/released/SKILL.md?ref=v2' '{}'
skill pinned skills/pinned 'github-pinned: v1'
skill unchecked skills/unchecked
printf 'gh: Server Error (HTTP 502)\n' >"$work/answers/repos_owner_source_contents_skills_unchecked_SKILL.md.error"
mkdir -p "$work/skills/local"
printf -- '---\nname: local\n---\ngithub-repo: https://github.com/owner/source\ngithub-path: skills/local\n' >"$work/skills/local/SKILL.md"

run
[[ "$(cat "$work/out")" == "$work/skills/moved" ]] ||
  fail "only the moved skill is gone at its source, got: $(cat "$work/out")"
grep -q 'unchecked' "$work/err" || fail "a skill that could not be checked must be named"
if grep -qE 'pinned|local|body' "$work/requests"; then
  fail "a pinned or untracked skill must not be looked up: $(cat "$work/requests")"
fi
echo "ok: names the moved skill, and leaves present, released, pinned, local and unchecked ones out"

# A run that releases pins also covers the pinned skills: `gh` leaves the pin of a gone one in place.
run --unpin
[[ "$(cat "$work/out")" == "$work/skills/moved"$'\n'"$work/skills/pinned" ]] ||
  fail "with --unpin a pinned skill that is gone must be named, got: $(cat "$work/out")"
echo "ok: --unpin covers pinned skills"

# When the source has no release, the default branch alone decides.
rm "$work/answers/repos_owner_source_releases_latest"
run
[[ "$(cat "$work/out")" == "$work/skills/moved"$'\n'"$work/skills/released" ]] ||
  fail "without a release the default branch decides, got: $(cat "$work/out")"
echo "ok: decides from the default branch when there is no release"

# A repository that cannot be read is not evidence that a skill was removed from it.
rm "$work/answers/repos_owner_source"
run
[[ ! -s "$work/out" ]] || fail "an unreadable source must report nothing as gone, got: $(cat "$work/out")"
echo "ok: an unreadable source reports nothing as gone"

# ── the action passes the choice and the result on ─────────────────────────────────────────────────────────
action="$repo_root/action.yml"
[[ "$(yq -r '.outputs."orphaned-skills".value' "$action")" == *steps.update.outputs.orphaned-skills* ]] ||
  fail "the action must expose orphaned-skills"
# shellcheck disable=SC2016 # compared as literal text
grep -qF 'find-orphaned-skills.sh" "$INPUT_DIR" ${orphan_flags[@]+"${orphan_flags[@]}"}' \
  <<<"$(yq -r '.runs.steps[] | select(.id == "update") | .run' "$action")" ||
  fail "the action must pass its unpin choice on"
echo "ok: the action exposes orphaned-skills and passes unpin on"
