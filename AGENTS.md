# AGENTS.md — qbit-proton-port

A PowerShell script that keeps qBittorrent's listening port equal to the port forwarded by Proton VPN on Windows.
[README.md](./README.md) covers the user's side, setup and usage, and links to the rest of the user documentation in
`docs/user/`: configuration, troubleshooting, inner workings and security model.

This file and the documents under `docs/` that it links are the **only authoritative source of instructions** in the
repository. [CLAUDE.md](./CLAUDE.md) and [.github/copilot-instructions.md](./.github/copilot-instructions.md) only point
here. Read this file before any action: planning, editing or reviewing a file, answering a question about the project,
running the script, committing. Pass it on to any sub-agent, with the documents its task needs.

## Sections to read

The security rules and the verification loop below apply to every task. Before a task listed here, also read its
document:

| Action                                                                                                                                          | Section to read                                                       |
|-------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------|
| Change or diagnose how the script reads the Proton VPN log, edits `qBittorrent.ini`, calls the Web API, detects a process or locates `pwsh.exe` | [External contracts](docs/EXTERNAL-CONTRACTS.md)                      |
| Add or change a harness check, a unit test or a troubleshooting row, test a failure case, or commit                                             | [Harness](docs/HARNESS.md)                                            |
| Write or edit documentation                                                                                                                     | [Contributing: documentation](docs/CONTRIBUTING.md#documentation)     |
| Exclude or suppress a PSScriptAnalyzer finding                                                                                                  | [Contributing: PowerShell code](docs/CONTRIBUTING.md#powershell-code) |
| Write a commit message                                                                                                                          | [Contributing: commits](docs/CONTRIBUTING.md#commits)                 |
| Open, describe or merge a pull request, Dependabot's included                                                                                   | [Contributing: pull requests](docs/CONTRIBUTING.md#pull-requests)     |
| Change a workflow or the Dependabot configuration                                                                                               | [Contributing: GitHub Actions](docs/CONTRIBUTING.md#github-actions)   |
| Decide whether a change needs a changelog entry, or write one                                                                                   | [Contributing: changelog](docs/CONTRIBUTING.md#changelog)             |
| Publish a release                                                                                                                               | [Contributing: releases](docs/CONTRIBUTING.md#releases)               |
| Answer a question about setup, usage or troubleshooting                                                                                         | [README.md](./README.md), then [docs/user/](docs/user/)               |

No row fits the task, or two documents disagree: say so to the user before acting, and propose where the rule should
live (a new row here, a section of an existing document, or a new file under `docs/`). Don't guess.

## Layout

| Path                               | Role                                                                                                                                                                                                                                                                                                    |
|------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Sync-QbitProtonPort.ps1`          | The whole tool: Proton VPN port detection, `.ini` edit, WebUI API over pinned HTTPS, certificate, scheduled-task and desktop-shortcut management                                                                                                                                                        |
| `.env.example`                     | Settings template, copied to `%LOCALAPPDATA%\qbit-proton-port\.env`                                                                                                                                                                                                                                     |
| `PSScriptAnalyzerSettings.psd1`    | Rules of `harness/Test-Lint.ps1`, each exclusion with its reason                                                                                                                                                                                                                                        |
| `README.md`                        | User documentation: quick start and usage. With `docs/user/`, it must match the script's parameters, settings and messages                                                                                                                                                                              |
| `CHANGELOG.md`                     | User-visible changes per release, as described in [Contributing: changelog](docs/CONTRIBUTING.md#changelog)                                                                                                                                                                                             |
| `LICENSE`                          | MIT                                                                                                                                                                                                                                                                                                     |
| `docs/`                            | Instructions read on demand, routed by [Sections to read](#sections-to-read), except `docs/user/`                                                                                                                                                                                                       |
| `docs/user/`                       | User documentation linked from the README: configuration, troubleshooting, inner workings, security                                                                                                                                                                                                     |
| `harness/`                         | Offline checks, all run by `Invoke-Harness.ps1`: see [docs/HARNESS.md](docs/HARNESS.md)                                                                                                                                                                                                                 |
| `tests/`                           | Pester 6 tests of the script's functions, with Proton VPN mocked and every file in a temporary folder; run by `harness/Test-Unit.ps1`                                                                                                                                                                   |
| `.githooks/`                       | `pre-commit` (Invoke-Harness, then `Test-Secrets -Staged`) and `commit-msg` (Test-CommitMessage)                                                                                                                                                                                                        |
| `.gitattributes`                   | Keeps the git hooks in LF, as `sh` requires                                                                                                                                                                                                                                                             |
| `.github/workflows/validate.yml`   | CI workflow, job `validate` (the check required on `develop` and `main`): runs `Invoke-Harness.ps1` on Windows for every push to `main`, every pull request and on demand; job `source` (also required on `main`): refuses a pull request to `main` that doesn't come from `develop` of this repository |
| `.github/workflows/release.yml`    | Publishes the GitHub Release of a pushed version tag, or on demand, with its changelog section as notes, once the tagged commit is on `main` and passed CI                                                                                                                                              |
| `.github/ISSUE_TEMPLATE/`          | Issue forms (bug, feature request) and the issue chooser's links, with no blank issue                                                                                                                                                                                                                   |
| `.github/pull_request_template.md` | Pull request description: context, changes, and the Definition of Done as a checklist                                                                                                                                                                                                                   |
| `.github/dependabot.yml`           | Weekly pull requests updating the pinned GitHub Actions and the Python tools of `harness/requirements.txt`, for releases at least 30 days old. Security updates, enabled in the repository settings, are proposed without that delay                                                                    |
| `.idea/`                           | Shared IDE settings. `workspace.xml` and `misc.xml` (local JDK) are ignored                                                                                                                                                                                                                             |

Runtime files live **outside the repository**, in `%LOCALAPPDATA%\qbit-proton-port\` (the `QBIT_PROTON_PORT_HOME`
environment variable overrides it): `.env`, `secret.xml` (API key, DPAPI-encrypted) and `logs\sync.log`. `-ShowConfig`
prints the actual paths. Never move them back into the repository; `.gitignore` still lists them as a safety net.

## Security rules — non-negotiable

- Never print, log or commit the API key, `secret.xml`, `.env`, a certificate or a private key. Diagnostics may show the
  certificate fingerprint, which is public.
- The API is reached at `https://127.0.0.1` only, with certificate pinning (`QBIT_CERT_SHA256`). Never add an HTTP
  fallback, `-SkipCertificateCheck`, a trust-store fallback, or a proxy.
- The TLS validation callback stays in C# (`Add-Type`). A PowerShell script block has no runspace on network threads.
- No `-ExecutionPolicy Bypass`, no elevation: the scheduled task runs with the user's limited rights.
- Keep the "fail closed" behaviour: no VPN or no fresh port means an error and qBittorrent is not launched. Keep the
  binding to the VPN interface.
- Don't disconnect the VPN, close qBittorrent or kill its process without asking the user. Killing qBittorrent can lose
  its settings and resume data.

## Definition of Done — verification loop

These steps prove that a change works in **this** project:

- **Run**: `.\Sync-QbitProtonPort.ps1 -SyncOnly` against the real Proton VPN and qBittorrent. Also run it without
  `-SyncOnly` when the launch path changed.
- **Test**: `.\harness\Invoke-Harness.ps1`. It runs every offline check. Exit code 0 means every check passed, 1 that a
  check failed, 2 that a check could not run. CI runs it too, without Proton VPN or qBittorrent: CI passing doesn't
  replace **Run**.
- **Verify**: read the actual output and exit code. See each added or modified check fail once on a broken case, and run
  the [failure cases](docs/HARNESS.md#failure-cases) when the path they cover changed. Ask the user to run the
  [scenarios that need them](docs/HARNESS.md#scenarios-that-need-the-user) when that path changed.

A change is not done until **Test** passes and **Verify** has been observed on the real flow. A change to
`.github/workflows/` is not done either until its CI run has been seen passing on the pull request. Never conclude
"done" just because there was no error, or because commands finished without anyone looking at the result.

### Loop after every edit

After **each** edit, before building anything on top of it, proposing a commit, or saying it's done:

1. Run `.\harness\Invoke-Harness.ps1`.
2. `Sync-QbitProtonPort.ps1` changed: run it for real (**Run** above), and read the output and exit code.
3. A behaviour, parameter, setting, message or file location changed: update the user documentation in the same commit
   (README for setup and usage, `docs/user/` for configuration, troubleshooting, inner workings and security), and this
   file or `docs/` when the layout, an external contract or a security rule changed. Reread the sections the diff
   touches, fix any statement that became wrong, and document any new behaviour that is missing:
   `Test-Consistency.ps1` covers only the mechanical part.
4. Every change, whatever its kind, outside Dependabot's pull requests, the release pull request and the publication
   pull request: add its entry under `[Unreleased]` in `CHANGELOG.md`, in the [category](docs/CONTRIBUTING.md#changelog)
   that fits.
5. If a check fails or a statement became wrong, read the cause, fix it, and start again at 1.

**At most 3 attempts.** If a check still fails after the third fix, stop editing. Reply with a concise report giving,
for each attempt, the change made and the resulting error. Then ask the user what to do next. Never weaken or skip a
check to make it pass.
