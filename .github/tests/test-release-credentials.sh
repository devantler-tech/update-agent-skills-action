#!/usr/bin/env bash
# Check the actual release consumer boundary and prove its unsafe mutations are refused.
# Releases get their token from the GitHub token broker (devantler-tech/monorepo ADR 0020): the
# shared release job proves its identity with an OIDC token, so this caller grants only
# id-token: write and forwards no App key. The broker issues a botantler App token, the identity
# the release-tag creation ruleset trusts (devantler-tech/.github#933, #1001).
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
check_release() {
  jq -e --argjson dry_run "$2" '
    .permissions == {} and (.jobs | keys) == ["release"] and
    (if $dry_run then .on == {"workflow_dispatch":null}
     else .on == {"push":{"branches":["main"]},"workflow_dispatch":null} end) and
    (.jobs.release.uses | test("^devantler-tech/\\.github/\\.github/workflows/create-release\\.yaml@[0-9a-f]{40}$")) and
    .jobs.release.with == {
      "dry-run":$dry_run,
      "disable-issue-side-effects":true,
      "warn-missing-breaking-bang":true
    } and
    .jobs.release.permissions == {"id-token":"write"} and
    (.jobs.release | has("secrets") | not)
  ' "$1" >/dev/null
}

yq -o=json '.' "$root/.github/workflows/release.yaml" >"$work/release.json"
yq -o=json '.' "$root/.github/workflows/release-preview.yaml" >"$work/preview.json"
if ! check_release "$work/release.json" false || ! check_release "$work/preview.json" true; then
  echo 'FAIL: release or preview changed its trigger, credentials or effect' >&2
  exit 1
fi
if [[ "$(jq -r '.jobs.release.uses' "$work/release.json")" != "$(jq -r '.jobs.release.uses' "$work/preview.json")" ]]; then
  echo 'FAIL: release and preview use different reusable workflow revisions' >&2
  exit 1
fi

for mutation in retired-mode inherit retired-key app-key no-oidc mutable live-preview side-effects dispatch-input; do
  # shellcheck disable=SC2016 # Literal GitHub expressions in boundary controls.
  case "$mutation" in
    live-preview) change='.jobs.release.with["dry-run"]=true' ;;
    retired-mode) change='.jobs.release.with["protected-release"]=true' ;;
    inherit) change='.jobs.release.secrets="inherit"' ;;
    retired-key) change='.jobs.release.secrets={RELEASE_APP_PRIVATE_KEY:"${{ secrets.RELEASE_APP_PRIVATE_KEY }}"}' ;;
    app-key) change='.jobs.release.secrets={APP_PRIVATE_KEY:"${{ secrets.APP_PRIVATE_KEY }}"}' ;;
    no-oidc) change='del(.jobs.release.permissions["id-token"])' ;;
    mutable) change='.jobs.release.uses="devantler-tech/.github/.github/workflows/create-release.yaml@main"' ;;
    side-effects) change='.jobs.release.with["disable-issue-side-effects"]=false' ;;
    dispatch-input) change='.on.workflow_dispatch.inputs["dry-run"]={"type":"boolean","default":false}' ;;
  esac
  jq "$change" "$work/release.json" >"$work/mutated.json"
  if check_release "$work/mutated.json" false; then
    echo "FAIL: accepted $mutation release boundary" >&2
    exit 1
  fi
done

jq '.jobs.release.with["dry-run"]=false' "$work/preview.json" >"$work/mutated.json"
if check_release "$work/mutated.json" true; then
  echo 'FAIL: the preview workflow accepted publication mode' >&2
  exit 1
fi
echo 'PASS: release and preview use the GitHub token broker and enforce their own mode'
