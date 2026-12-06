# Contributing

Routed from [AGENTS.md](../AGENTS.md#sections-to-read). Its security rules and verification loop apply to every change.

## Contents

| Action                                                   | Section to read                     |
|----------------------------------------------------------|-------------------------------------|
| Enable the git hooks, install the tools of the checks    | [Setup](#setup)                     |
| Exclude or suppress a PSScriptAnalyzer finding           | [PowerShell code](#powershell-code) |
| Write a commit message                                   | [Commits](#commits)                 |
| Open, describe or merge a pull request                   | [Pull requests](#pull-requests)     |
| Change a workflow or the Dependabot configuration        | [GitHub Actions](#github-actions)   |
| Write or edit documentation                              | [Documentation](#documentation)     |
| Number a version, write the changelog, publish a release | [Releases](#releases)               |

## Setup

### Git hooks

The git hooks apply only once enabled in the clone. Before the first commit, check that `git config core.hooksPath`
returns `.githooks`, and otherwise enable them:

```powershell
git config core.hooksPath .githooks
```

### Tools

Some checks need tools that don't ship with Windows. Install them at the versions CI uses:

```powershell
python -m pip install -r harness/requirements.txt                       # zizmor, audit of the workflows
Install-Module Pester -RequiredVersion 6.1.0 -Force -SkipPublisherCheck  # Pester 6, unit tests
Install-PSResource PSScriptAnalyzer -Version 1.25.0 -Scope CurrentUser -TrustRepository  # static analysis
```

`-SkipPublisherCheck` is needed because Windows ships an old Pester 3 signed by another publisher. Any Pester 6.x and
any PSScriptAnalyzer version work locally (`Update-Module Pester` keeps Pester current); CI pins both versions in the
[CI workflow](../.github/workflows/validate.yml), updated by hand since Dependabot doesn't follow PowerShell Gallery
modules.

The local zizmor stays at the version pinned in [`harness/requirements.txt`](../harness/requirements.txt): after a
Dependabot update of that file is merged, run the `pip install` command above again. An older version can miss a finding
that CI reports. `Test-Workflows.ps1` prints the version it ran.

## PowerShell code

`Test-Lint.ps1` runs PSScriptAnalyzer on every PowerShell file, and every error or warning fails it. A rule that doesn't
fit the whole repository is excluded in [`PSScriptAnalyzerSettings.psd1`](../PSScriptAnalyzerSettings.psd1), with the
reason in a comment. A single finding that is wrong where it occurs is suppressed there, with a
`[Diagnostics.CodeAnalysis.SuppressMessageAttribute()]` and its `Justification`. Never exclude or suppress a finding
only to make the check pass.

A missing tool makes its check exit 2 ("could not run"): the pre-commit hook lets the commit through with a warning, but
CI installs every tool and stays strict.

## Commits

- Commit messages are in English, 50 words at most. Start with one of these prefixes: `feat`, `fix`, `chore`, `docs`,
  `refactor`, `test`, `build`, `revert`. The subject has no final period.
- No AI attribution in commits or pull request descriptions: no `Co-Authored-By`, no "Generated with".
- The author email for this repository is the GitHub no-reply address, set in the local git config.

The [commit-msg hook](../.githooks/commit-msg) checks all of this except the language and the email. CI checks the same
rules on the commits of each pull request and on the commits pushed to `main`, merges and Dependabot's commits excepted.
To check a branch before pushing it:

```powershell
.\harness\Invoke-Harness.ps1 -CommitRange origin/develop..HEAD
```

## Pull requests

### Branches and merges

- Two branches are protected, and neither accepts a direct push. `develop` is the default branch and the integration
  branch: every working pull request targets it, Dependabot's and urgent fixes included. `main` is the publication
  branch: it only moves through the **publication pull request** from `develop` to `main`, merged with a merge commit
  when a version is released (see [Release steps](#release-steps)); `develop` is kept.
- The `validate` check is required on both branches, and the `source` check also on `main`, which thus refuses a pull
  request from any branch other than `develop` of this repository. A pull request to `develop` is merged on a branch up
  to date with `develop`: a branch behind it is updated first (*Update branch* on the pull request), which runs CI again
  on the result. `main` doesn't require this: its merge commit never goes back to `develop`, so requiring it would block
  the next publication pull request.
- Dependabot's pull requests are merged with a merge commit, like the others: its commits keep their own messages and
  release notes, which the commit checks skip.

### Description

The description follows the [pull request template](../.github/pull_request_template.md): every section is kept. In
*Verification*, a box whose point doesn't apply to the change is removed, such as the real run for a change that doesn't
touch the script; the harness box applies to every change and always stays. A kept box is ticked only when its point was
actually verified, and an empty one is explained under *Details*. The *Validated trials* list completes the boxes: it
lists the cases tried for real and approved by the user, and is removed when there is none. Issues are opened through
the forms of [`.github/ISSUE_TEMPLATE/`](../.github/ISSUE_TEMPLATE/config.yml), whose warning about secrets matches the
[security rules](../AGENTS.md#security-rules--non-negotiable).

No hook checks a pull request description, and a squash message written on GitHub is only checked by CI on the next
publication pull request: apply the commit rules by hand.

## GitHub Actions

### Pinned actions

Actions are pinned to a commit SHA, with the version in a comment (`uses: owner/action@<sha>  # vX.Y.Z`): a tag can be
moved to other code. The repository's Actions settings enforce it (*Require actions to be pinned to a full-length commit
SHA*). [Dependabot](../.github/dependabot.yml) updates the SHA and the comment together.

### Required jobs

The protection of `develop` and `main` requires the `validate` job of the
[CI workflow](../.github/workflows/validate.yml). Every check of the code runs in that job, through
`Invoke-Harness.ps1`, so a new check is required as soon as it is added to the harness. The protection of `main` also
requires the `source` job, which runs on a pull request to `main` only and checks that it comes from `develop` of this
repository. Don't rename either job. Any other separate job is not required by the protection: add one only behind an
aggregating job named `validate`, which `needs` it and fails unless every job it needs succeeded.

CI runs on every pull request, on every push to `main` and on demand. A push to `develop` doesn't run it: a pull request
to `develop` is up to date before its merge, and its run already checked the merged code.

### Workflow scripts

A value from the event (branch name, title, SHA) reaches a `run:` script through `env:`, never as `${{ }}` inside the
script: expanded there, it would be code.

`Test-Workflows.ps1` audits the workflows with [zizmor](https://docs.zizmor.sh/), and every finding fails it. A finding
accepted on purpose is ignored on its line with `# zizmor: ignore[<audit>]`, followed by the reason. The version of
zizmor is pinned in [`harness/requirements.txt`](../harness/requirements.txt), which Dependabot updates like the
actions.

## Documentation

Documentation is in English. It describes the result, not the process.

The README and [`docs/user/`](user/) are the user's documentation: the README holds the setup and usage, and links to
the rest. [AGENTS.md](../AGENTS.md) and the other files of this folder hold the instructions for agents and
contributors. The [verification loop](../AGENTS.md#loop-after-every-edit) sets when they are updated.

### Wording

- A heading or a table column header is a noun phrase, such as "Sections to read", "Coverage of the checks" or "Role",
  never a clause such as "Where to look", "How it works" or "What it does".
- An action of a routing or contents table starts with a verb, in the affirmative: "Publish a release".
- A sentence states the rule or the result in the affirmative, not the reasons or the search that led to it.

### New documents

A new file under `docs/` gets a row in [Sections to read](../AGENTS.md#sections-to-read), and starts with the line
`Routed from [AGENTS.md](../AGENTS.md#sections-to-read).`, followed by what it covers.

A new file under `docs/user/` gets a row in the [Documentation](../README.md#documentation) table of the README instead,
and starts with the line "Part of the user documentation.", its last two words linking to that table.

### Section references

An agent that follows a link without anchor reads the whole file; with the anchor, it reads only the section. These
rules apply to every file of the repository except `CHANGELOG.md`.

- A reference to a section is a link to its anchor: `[Commits](#commits)` in the same file,
  `[Harness: failure cases](HARNESS.md#failure-cases)` in another. The section sign (`§`) appears only in code.
- A link aimed at one section carries its anchor. A link without anchor means the whole file; a link to `#contents`
  makes the reader start from the contents and read only the section it needs.
- In a script, a workflow, a git hook or `harness/requirements.txt`, a comment or message refers to a section as
  `<file>.md#<anchor>`, the path from the repository root, which an agent passes to its read tool as is: never
  `(docs/CONTRIBUTING.md, Setup)`.
- A section that references need to target is short: one over 50 lines without subsection is split into subsections by
  topic, so that a link points to 20 to 40 lines.

### Contents and routing tables

A file under `docs/` over 100 lines opens, after its introduction, on a `## Contents` section that links to each of its
other level-2 sections. AGENTS.md, README.md and CHANGELOG.md have none: AGENTS.md is read whole, and the README is the
user's.

The routing table of [AGENTS.md](../AGENTS.md#sections-to-read) and the contents tables follow one model: two columns,
"Action" and "Section to read"; the action in the infinitive ("Publish a release"), the section as a link to its anchor.

### Line width

Paragraphs and list items of a Markdown file wrap at 120 characters, the IDE's right margin, each line filled as far as
it goes; a changed paragraph is rewrapped whole, so that no line stays cut short. A link, its target included, and
inline code are never split: the break goes before them. No line starts with `:`, `;`, `?` or `!`. A paragraph that a
link or inline code pushes past 120 characters is enclosed in `<!-- @formatter:off -->` and `<!-- @formatter:on -->`.
Tables and code blocks are exempt. Full-line comments of scripts and workflows wrap at 120 characters too, a sentence
cut only where it no longer fits.

### Checked rules

`Test-Consistency.ps1` checks the section sign outside code, the width and the first character of Markdown lines, the
width of comments, the contents of a long file under `docs/`, the form and anchors of section references in scripts,
workflows and hooks, and refuses, outside `CHANGELOG.md`, a heading or a column header that starts with "What", "When",
"Where", "Why" or "How". Filling each line, the length of sections and the rest of the wording are checked by reading.

### Duplicated rules

Some rules are written in several places on purpose, each copy for its own reader. A change to one of them updates all
its copies in the same commit:

| Rule                                                                                            | Copies                                                                                                                                                                                                                              |
|-------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Read AGENTS.md before any action                                                                | [AGENTS.md](../AGENTS.md), [CLAUDE.md](../CLAUDE.md), [copilot-instructions.md](../.github/copilot-instructions.md)                                                                                                                 |
| Enable the git hooks (`git config core.hooksPath .githooks`)                                    | [Git hooks](#git-hooks), [`pre-commit`](../.githooks/pre-commit), [`commit-msg`](../.githooks/commit-msg)                                                                                                                           |
| Commit rules: prefixes, 50 words, no final period, no AI attribution                            | [Commits](#commits), the header of [`Test-CommitMessage.ps1`](../harness/Test-CommitMessage.ps1), [`commit-msg`](../.githooks/commit-msg)                                                                                           |
| Changelog subsections and their order                                                           | [Changelog](#changelog), the introduction of [CHANGELOG.md](../CHANGELOG.md), rule 11 of [`Test-Consistency.ps1`](../harness/Test-Consistency.ps1)                                                                                  |
| Read the 💥 Upgrade section before a major version                                              | [README](../README.md#updating), the introduction of [CHANGELOG.md](../CHANGELOG.md)                                                                                                                                                |
| Verification boxes and validated trials: remove what doesn't apply, tick only what was verified | [Description](#description), the comments of the [pull request template](../.github/pull_request_template.md)                                                                                                                       |
| Headings, section sign, line width, contents and references in scripts                          | [Wording](#wording), [Section references](#section-references), [Line width](#line-width), [Contents and routing tables](#contents-and-routing-tables), rules 12 to 16 of [`Test-Consistency.ps1`](../harness/Test-Consistency.ps1) |

## Releases

A release is an annotated git tag on a commit of the publication branch, `main`, published as a GitHub Release whose
notes are the version's section of [CHANGELOG.md](../CHANGELOG.md). The tag defines the version: besides it, only the
changelog heading written in the release pull request names it.

The tag follows semantic versioning, `MAJOR.MINOR.PATCH`, without a prefix: `1.0.0`, never `v1.0.0`. Choose the number
to increment from all the changes since the previous release, as seen by a user who already runs the script:

| Number  | Incremented when                                                                                                                                             |
|---------|--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `MAJOR` | An existing setup needs the user to act: a parameter or setting is removed or renamed, a runtime file moves, or the scheduled task must be registered again. |
| `MINOR` | A parameter, setting or behaviour is added, and an existing setup keeps working unchanged.                                                                   |
| `PATCH` | Anything else: a fix, documentation, the harness, CI.                                                                                                        |

Incrementing a number resets the ones after it: `1.4.2` becomes `1.5.0` or `2.0.0`.

### Changelog

[CHANGELOG.md](../CHANGELOG.md) follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), with an emoji per
category so that the content of a release shows at a glance. Every pull request adds its entries under
`## [Unreleased]`, except Dependabot's, the release pull request and the publication pull request, in these subsections,
each once and in this order:

| Subsection             | Content                                                                                                             | Usual commit prefix                  |
|------------------------|---------------------------------------------------------------------------------------------------------------------|--------------------------------------|
| `### 💥 Upgrade`       | What an existing setup must do, such as registering the scheduled task again. Required in a version raising `MAJOR` |                                      |
| `### 🚀 Added`         | A new parameter, setting or behaviour                                                                               | `feat`                               |
| `### 🔄 Changed`       | An existing behaviour that works differently                                                                        | `feat`, `fix`                        |
| `### ⏳ Deprecated`    | Something that still works but will be removed                                                                      |                                      |
| `### 🔥 Removed`       | Something that no longer exists                                                                                     |                                      |
| `### 🐛 Fixed`         | A bug fix                                                                                                           | `fix`                                |
| `### 🔒 Security`      | A fix or hardening of the [security model](user/SECURITY.md)                                                        | `fix`                                |
| `### 📝 Documentation` | The user documentation (README, `docs/user/`) or the contributor documentation                                      | `docs`                               |
| `### 🧹 Maintenance`   | The harness, CI, tests, dependencies, refactoring                                                                   | `chore`, `build`, `test`, `refactor` |

An entry describes the result for its reader, in one line, not the commits. `Test-Consistency.ps1` checks the format,
the subsections and their order, the order of the versions and their dates, the link references and the `💥 Upgrade`
section of a major version. The presence of an entry and its wording are checked by reading.

### Release steps

1. **Release pull request** to `develop`, titled `chore: version <version>`: in `CHANGELOG.md`, rename `## [Unreleased]`
   to `## [<version>] - <YYYY-MM-DD>`, add an empty `## [Unreleased]` above it, and update the link references at the
   end of the file (`[Unreleased]` compares `<version>...HEAD`, `[<version>]` compares the previous version with
   `<version>`).
2. **Merge it.**
3. **Publication pull request** from `develop` to `main`, with the same title and the version's changelog section as
   description, each wrapped line joined to the previous one: GitHub shows every newline of a description. Merge it with
   a merge commit, keep `develop`, then check that the latest run of the `CI` workflow on `main` passed, in the Actions
   tab of the GitHub repository.
4. **Tag on `main`**, never on `develop` or on a working branch: the tag points to the state of `main` that users
   download.

   ```powershell
   git switch main
   git pull --ff-only
   git tag -a <version> -m "<version>"
   git push origin <version>
   ```

5. **Check the release.** Pushing the tag runs the [Release workflow](../.github/workflows/release.yml). It checks that
   the tagged commit is on `main` and that CI passed on it, then publishes the GitHub Release with the version's
   changelog section as notes, its wrapped lines joined in the same way. Check its run, then the release page.

A tag published without its GitHub Release, or whose run failed, is published again on demand:
`gh workflow run release.yml -f tag=<version>`. That run reads `CHANGELOG.md` from `main`, and fails if started from
another branch.

- **Annotated tag** (`-a`): it records the author and the release date, which a lightweight tag doesn't.
- **Ask before publishing.** `git push` of the tag, and `gh workflow run release.yml`, make the version public: get the
  user's approval before running them.
- **Never move or delete a published tag**: a clone that already fetched it would keep the old target. Fix a mistake
  with a new release. The `Version tags` ruleset of the repository refuses the update or deletion of any tag on GitHub.
