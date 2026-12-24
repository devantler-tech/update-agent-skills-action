# Update Agent Skills

Keep the agent skills in your repository up to date, the way Dependabot does for packages. This action
checks every installed skill that is not pinned against the repository it came from, updates it, and tells
you whether anything changed. With the workflow below, you review the change in a pull request before your
agents use it.

Install the skills you want updated without a pin. A pinned skill stays at its version until you
[release the pin](#holding-a-skill-at-a-commit).

It works with skills installed by [`gh skill`](https://github.blog/changelog/2026-04-16-manage-agent-skills-with-github-cli/)
for any agent, such as GitHub Copilot and Claude Code. You need no lockfile: each `SKILL.md` names its own source.

## Usage

### Scheduled update PR

Set `dir` to the folder your skills are in. That is `.claude/skills` when you installed them for Claude Code only.

When using `GITHUB_TOKEN` to open the pull request, enable **Allow GitHub Actions to create and approve pull requests** in the repository's [Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository). The job permissions below do not enable that repository setting.

```yaml
name: Update Agent Skills

on:
  schedule:
    - cron: "0 6 * * *"
  workflow_dispatch:

permissions: {}

jobs:
  update:
    runs-on: ubuntu-latest
    permissions:
      contents: write
      pull-requests: write
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false

      - id: update
        uses: devantler-tech/update-agent-skills-action@f1024ad646b96c64c6afb640fe534bd9b5771f7d # v2.1.0
        with:
          dir: .agents/skills

      - if: steps.update.outputs.changed == 'true'
        uses: peter-evans/create-pull-request@197560e40247a4a511e4a792e6dbcfbcabd37b03 # v8.1.4
        with:
          sign-commits: true
          token: ${{ github.token }}
          branch-token: ${{ github.token }}
          commit-message: "chore(deps): update agent skills"
          title: "chore(deps): update agent skills"
          body: |
            ```
            ${{ steps.update.outputs.updated-skills }}
            ```
          branch: deps/agent-skills-update
          labels: dependencies,automation
```

For scheduled, signed update PRs, use the [reusable update workflow](docs/update-workflow.md), including its inputs and credential requirements.

### Plugin directory layout

For repositories that organise skills into subdirectories (e.g. a plugin marketplace):

```yaml
# plugins/
#   go/skills/golang-pro/SKILL.md
#   github/skills/github-issues/SKILL.md
#   ...

- id: update
  uses: devantler-tech/update-agent-skills-action@f1024ad646b96c64c6afb640fe534bd9b5771f7d # v2.1.0
  with:
    dir: plugins   # discovers plugins/go/skills, plugins/github/skills, … and updates each
```

### Holding a skill at a commit

When a new upstream version of one skill is unsafe for your repository, hold that skill at the commit you already reviewed and let every other skill keep updating:

```yaml
- id: update
  uses: devantler-tech/update-agent-skills-action@f1024ad646b96c64c6afb640fe534bd9b5771f7d # v2.1.0
  with:
    dir: .agents/skills
    pins: |
      # Remove once owner/repo#123 is fixed upstream.
      .agents/skills/git-commit 0123456789abcdef0123456789abcdef01234567
```

Each line names an installed skill directory under `dir` and a full 40-character upstream commit.
Blank lines and `#` comments are ignored. Before updating, the action reinstalls each listed skill
from the repository and path in its own `github-*` metadata with `gh skill install --pin`,
replacing the whole skill directory with the content of that commit and recording
`metadata.github-pinned`. `gh skill update --all` then skips it, so the pin arrives in the normal
update pull request. A run with the same pins changes nothing.

A short or malformed commit, a directory that is not an installed skill, a skill outside `dir` or
a repeated skill stops the run before any skill changes, including unpinned updates. With `dry-run`
the action validates and reports the pins without applying them. `mark-internal` still applies to a
pinned skill.

A pin is a temporary hold, not a fork: name the issue that tracks its removal in a comment, and remove the line once the upstream problem is fixed. Removing the line does not release the skill by itself, because its `metadata.github-pinned` stays; reinstall the skill without `--pin`, or run once with `unpin: true`, which clears every pin under `dir`, to release it.

### Skills that are gone at their source

A source repository can move, rename or remove a skill. `gh skill update` then still reports
the skill as up to date, so your copy stops getting updates. This action checks for that after every update.
It names each such skill in a warning, in the `orphaned-skills` output and in `updated-skills`. The run
still succeeds.

- **The skill was moved or renamed:** delete your copy and install it from its new folder with `gh skill install`.
  Look for a new name too, not only the old one. If your repository checks for hand-edited skills, that check may
  reject the new copy until you allow it.
- **The skill was removed:** delete your copy, or keep it and maintain it yourself.

Pinned skills are left out, unless `unpin` is `true`. A skill that cannot be checked, for example because of a network error, gets its
own warning and is not reported as gone.

The examples pin verified releases. Check the
[action releases](https://github.com/devantler-tech/update-agent-skills-action/releases) for a newer version.

## Inputs

| Name            | Description                                                                                                                                                                                          | Required | Default               |
|-----------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------|-----------------------|
| `dir`           | Directory to scan for installed skills                                                                                                                                                               | No       | `.`                   |
| `dry-run`       | When `true`, pass `--dry-run` (report without modifying files)                                                                                                                                       | No       | `false`               |
| `unpin`         | When `true`, pass `--unpin` (clear pinned versions and include pinned skills)                                                                                                                        | No       | `false`               |
| `mark-internal` | When `true`, set `metadata.internal: true` on every `SKILL.md` under `dir` after updating                                                                                                            | No       | `false`               |
| `pins`          | Skills to hold at a reviewed upstream commit, one per line as `<skill-dir> <40-character commit>`. See [Holding a skill at a commit](#holding-a-skill-at-a-commit). Cannot be combined with `unpin`. | No       | `""`                  |
| `gh-version`    | Minimum required `gh` version (must support `gh skill`)                                                                                                                                              | No       | `2.90.0`              |
| `github-token`  | GitHub token exposed to `gh` as `GH_TOKEN`                                                                                                                                                           | No       | `${{ github.token }}` |

The action finds every `SKILL.md` under `dir` and runs `gh skill update --all --dir <skills-dir>`
once for each directory containing those skills. It supports the standard layout
(`.agents/skills/`) and nested layouts like `plugins/<plugin>/skills/<skill>/`.

Set `dir` to a directory containing skills, such as `.agents/skills`, rather than an individual
skill directory. An input that itself contains `SKILL.md` is refused before any update or pin is
applied, so its sibling skills cannot be changed outside the requested scope.

Tools that honour `metadata.internal: true`, such as `npx skills`, stop offering vendored
development skills as if the repository published them. Because an upstream change replaces the
whole file, `mark-internal` runs on every update. It leaves already-marked files untouched and is
skipped with `dry-run`. It requires mikefarah `yq` v4 (preinstalled on GitHub-hosted runners).

## Outputs

| Name              | Description                                                                                                                                                                                                                                                                       |
|-------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `changed`         | `true` when any file in an installed skill's directory (the directory holding its `SKILL.md`) was added, removed or modified — content, executable bit or symlink target — so an update that touches only a bundled script, reference or template still counts; `false` otherwise |
| `updated-skills`  | Cleaned stdout from `gh skill update --all`, or `No installed skills found.` for an empty scan. Use `changed` to detect changes.                                                                                                                                                  |
| `orphaned-skills` | Installed skills whose folder is gone at their source, one directory per line; blank when there are none. See [Skills that are gone at their source](#skills-that-are-gone-at-their-source).                                                                                      |

## Requirements

- A trusted runner-provided `gh` with `gh attestation` support. Same bootstrap behaviour as `setup-agent-skills`: if it is older than **2.90.0**, the action downloads the required GitHub CLI release archive on Linux or macOS (amd64/arm64) and verifies its GitHub artifact attestation before installation. Windows runners must pre-install `gh >= 2.90.0`.

## Works well with

- [Setup Agent Skills](https://github.com/devantler-tech/setup-agent-skills-action) installs skills in a
  GitHub Actions job.
- [Guard Installed Skill Edits](https://github.com/devantler-tech/guard-installed-skill-edits-action)
  stops edits to an installed skill that the next update would remove.

## Maintainers

Release and release-recovery steps are in [Releasing](docs/releasing.md). Repository conventions are in
[`AGENTS.md`](AGENTS.md).
