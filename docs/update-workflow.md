# 🔄 Update Agent Skills

<a name="workflow-update-agent-skills"></a>

This reusable workflow runs on GitHub.com, using its self repository references and workflow identity contexts.

<details>
<summary>Purpose, interface and usage</summary>

[.github/workflows/update-agent-skills.yaml](../.github/workflows/update-agent-skills.yaml) keeps
installed agent skills (Copilot, Claude Code, …) up-to-date via
[`gh skill update --all`](https://github.blog/changelog/2026-04-16-manage-agent-skills-with-github-cli/),
opening a PR with any changes. Each installed `SKILL.md`'s `metadata.github-*` frontmatter is the
source of truth. The workflow requires no lockfile and works with any mix of `gh skill`-compatible
upstreams.

## Usage

```yaml
on:
  schedule:
    - cron: "0 6 * * *"
  workflow_dispatch:

jobs:
  update-agent-skills:
    uses: devantler-tech/update-agent-skills-action/.github/workflows/update-agent-skills.yaml@<full-commit-sha> # vX.Y.Z
    permissions:
      contents: write
      pull-requests: write
      id-token: write # always required: GitHub checks the called jobs' permissions at startup
    with:
      dir: .agents/skills
      # Optional: keep vendored skills out of `npx skills add <owner>/<repo>` listings.
      mark-internal: true
```

The workflow assumes skills were previously installed with [`devantler-tech/setup-agent-skills-action`](https://github.com/devantler-tech/setup-agent-skills-action) (or `gh skill install` directly) — the committed `SKILL.md` files carry the upstream pointers.

With the default `GITHUB_TOKEN`, enable **Allow GitHub Actions to create and approve pull requests** in the repository's [Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository). Job permissions alone do not enable it.

Every caller job grants `id-token: write`, even with the default token: GitHub checks a called job's
permissions when it loads the run, and a caller that grants less fails at startup.

To open the PR with a GitHub App token instead, set `use-app-token: true`. The token comes from the
devantler-tech GitHub token broker, so this works only in devantler-tech repositories, on `main`. No
App key is passed:

```yaml
jobs:
  update-agent-skills:
    uses: devantler-tech/update-agent-skills-action/.github/workflows/update-agent-skills.yaml@<full-commit-sha> # vX.Y.Z
    permissions:
      contents: write
      pull-requests: write
      id-token: write
    with:
      dir: .agents/skills
      use-app-token: true
```

## Secrets and Inputs

| Key              | Type            | Default                            | Required | Description                                                                                                                                                           |
|------------------|-----------------|------------------------------------|----------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `dir`            | Input (string)  | `.`                                | No       | Directory to scan for installed skills (passed to `gh skill update --dir`)                                                                                            |
| `unpin`          | Input (boolean) | `false`                            | No       | When `true`, pass `--unpin` (clear pinned versions)                                                                                                                   |
| `mark-internal`  | Input (boolean) | `false`                            | No       | When `true`, set `metadata.internal: true` on every `SKILL.md` under `dir` after updating, so `npx skills` stops offering vendored skills as the repository's own     |
| `pins`           | Input (string)  | `""`                               | No       | Skills to hold at a reviewed upstream commit                                                                                                                          |
| `gh-version`     | Input (string)  | `2.90.0`                           | No       | Minimum required `gh` version (must support `gh skill`)                                                                                                               |
| `pr-per-skill`   | Input (boolean) | `false`                            | No       | Open one PR per changed skill                                                                                                                                         |
| `pr-branch`      | Input (string)  | `deps/agent-skills-update`         | No       | Branch the update PR is opened from                                                                                                                                   |
| `pr-title`       | Input (string)  | `chore(deps): update agent skills` | No       | Title of the update PR                                                                                                                                                |
| `pr-labels`      | Input (string)  | `dependencies,automation`          | No       | Comma-separated labels for the update PR                                                                                                                              |
| `commit-message` | Input (string)  | `chore(deps): update agent skills` | No       | Commit message for the update PR                                                                                                                                      |
| `dry-run`        | Input (boolean) | `false`                            | No       | Skip update and PR creation (validate workflow interface only)                                                                                                        |
| `use-app-token`  | Input (boolean) | `false`                            | No       | Create the update PR with a GitHub App token from the devantler-tech GitHub token broker, so it triggers the caller's CI. devantler-tech repositories only, on `main` |

> **Note:** The calling workflow must grant `contents: write` and `pull-requests: write` permissions.

Set `pins` using one `<skill-dir> <40-character commit>` per line. The input allows `#` comments.
The workflow reinstalls each listed skill at that commit with `gh skill install --pin` before
updating, so the update PR carries the pin and every other skill keeps updating. Any invalid line
fails the run. Use `pins` and `unpin` in separate runs.

With `pr-per-skill: true`, the workflow opens one PR per changed skill from
`<pr-branch>-<skill>`, titled `<pr-title> (<skill path>)`. A blocked skill holds back only itself.
A change outside every skill fails the run.

Each PR body states the skill's upstream repository and path, its old and new tree with the
upstream commits that hold them and a compare link, the upstream commits touching that path
(subjects shown as inert, untrusted text), the licence at both commits and whether the upstream
is archived or renamed. A changed licence, an archived or renamed upstream, or a range that cannot
be resolved adds a warning at the top. The PR states each unresolved fact as unknown.

All descriptions in a run share a 30-minute budget. A skill whose description exceeds that budget
gets a warning to review it by hand, and its PR still opens. Opt in only once any follow-up job,
auto-merge rule or review exemption matching the exact `pr-branch` also accepts the per-skill
branches. The `skills` output lists each skill and its branch suffix.

</details>

## GitHub CLI digest maintenance

This repository refreshes its declared GitHub CLI release digests weekly and on demand through
[the reviewed digest updater](../.github/workflows/refresh-gh-digests.yaml). It resolves the shared
installer version, validates every supported platform, then opens or returns to draft a signed PR
containing only the digest manifest. No-change runs mint no write token. The draft must pass normal
review and CI before its digests become installer authority; unsupported custom versions retain
their warning and existing verification behavior.

