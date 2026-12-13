#!/usr/bin/env bash
# Only the daily schedule and explicit apply workflow may run live triage.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

scheduled="$(yq -o=json '.' "$root/.github/workflows/stale-issues.yaml")"
manual="$(yq -o=json '.' "$root/.github/workflows/stale-issues-apply.yaml")"

jq -en --argjson scheduled "$scheduled" --argjson manual "$manual" '
  def triage_caller:
    .permissions == {} and
    .concurrency == {"group":"stale-issues-caller","cancel-in-progress":false} and
    (.jobs | keys) == ["triage"] and
    .jobs.triage.if == "${{ github.repository_owner == '\''devantler-tech'\'' }}" and
    .jobs.triage.permissions == {"issues":"write","actions":"write"} and
    (.jobs.triage.uses | test("^devantler-tech/\\.github/\\.github/workflows/triage-stale-issues\\.yaml@[0-9a-f]{40}$"));

  ($scheduled | triage_caller and
    (.on | keys) == ["pull_request","schedule","workflow_dispatch"] and
    (.on.schedule | length) > 0 and
    .on.pull_request.paths == [
      ".github/workflows/stale-issues.yaml",
      ".github/workflows/stale-issues-apply.yaml"
    ] and
    .on.workflow_dispatch == null and
    .jobs.triage.with["dry-run"] == "${{ github.event_name != '\''schedule'\'' }}") and
  ($manual | triage_caller and
    .on == {"workflow_dispatch":null} and
    .jobs.triage.with["dry-run"] == false) and
  $scheduled.jobs.triage.uses == $manual.jobs.triage.uses
' >/dev/null
echo 'PASS: manual triage previews by default and explicit apply shares the scheduled write boundary'
