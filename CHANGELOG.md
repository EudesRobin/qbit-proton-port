# Changelog

The changes of each release, sorted by category: 💥 upgrade steps, 🚀 new features, 🔄 changes, ⏳ deprecations, 🔥 removals,
🐛 fixes, 🔒 security, 📝 documentation, 🧹 maintenance. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and version numbers follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html), as described in
[Contributing: releases](docs/CONTRIBUTING.md#releases). Before updating to a new major version, read its **💥 Upgrade**
section: an existing setup needs you to act.

## [Unreleased]

### 🧹 Maintenance

- CI tools updated: Pester 6.2.0 and zizmor 1.33.1.

## [1.1.1] - 2026-12-06

### 📝 Documentation

- Issue forms for bugs and feature requests, and a pull request template with the Definition of Done as a checklist,
  from which the points that don't apply to the change are removed.
- Setup and updating take the latest release from `main`, or its ZIP, rather than the unreleased `develop`.
- Contributor documentation rules: a section is referred to by a link to its anchor, or as `<file>.md#<anchor>` in
  scripts and workflows; Markdown lines of 120 characters; a contents table in long documents, on the model of the
  routing table; headings as noun phrases and table actions as affirmative verbs. Contributing sections split so that a
  reference can target each topic. Headings renamed accordingly.
- The pull request template lists the trials run for real and approved by the user.
- Contributors reinstall the pinned zizmor after each update of `harness/requirements.txt`.
- The README keeps the setup and usage; configuration, troubleshooting, inner workings and security move to
  `docs/user/`, which `Test-Consistency.ps1` checks against the script with the README.

### 🧹 Maintenance

- Development on `develop`, the default branch; `main` only moves when a version is released, through the publication
  pull request from `develop`. The `source` CI check refuses a pull request to `main` from any other branch.
- Markdown and YAML files reformatted, with Markdown and code comments wrapped at 120 characters, each line filled; the
  Release workflow joins the wrapped lines of the changelog section, so that release notes keep one line per entry.
- `Test-Consistency.ps1` checks the section sign, the width of Markdown lines and comments, the contents of long
  documents, the section references of scripts, workflows and hooks, and headings that start with What, When, Where, Why
  or How; a CI workflow comment naming a section that didn't exist is fixed.
- `Test-Harness.ps1` runs its cases in parallel, about three times faster, and `-Check` runs the cases of one check.

## [1.1.0] - 2026-10-15

### 🚀 Added

- `-NewShortcut` creates the desktop shortcut that syncs the port, then starts qBittorrent, with qBittorrent's icon.

### 🐛 Fixed

- With PowerShell from the Microsoft Store, the scheduled task ran `pwsh.exe` from a versioned folder and stopped
  working at the next PowerShell update. Run `-RegisterTask` again to fix an existing task.

### 🧹 Maintenance

- The changelog cases of the harness pass whatever `[Unreleased]` holds.

## [1.0.3] - 2026-10-13

### 📝 Documentation

- Contributor documentation aligned with ia-tools: Definition of Done named as such and extended to workflow changes,
  changelog rule scoped, list of what no check covers, rules duplicated on purpose, and the rule for adding a document
  under `docs/`.
- Commit messages are written in English.

### 🧹 Maintenance

- The harness reports `PASSED` or `FAILED` instead of `GREEN` or `RED`, and the documentation says that a check passes
  or fails.
- The Release workflow publishes a version only if its tag points to a commit of `main` on which CI passed.

## [1.0.2] - 2026-10-12

### 🧹 Maintenance

- The Release workflow run on demand fails unless started from `main`.
- On GitHub, version tags can no longer be updated or deleted, every action must be pinned to a commit SHA, and
  Dependabot proposes security updates without the 30-day delay.
- Dependabot's pull requests are merged like the others, and the commit checks skip its commits.

## [1.0.1] - 2026-10-03

### 📝 Documentation

- Changelog, and the steps to publish a release.

### 🧹 Maintenance

- CI: one log group per check with its duration, a table of results in the job summary, and each problem annotated on
  its file and line in the pull request.
- CI checks the commit messages of each pull request and of each push to `main`.
- Each version tag is published as a GitHub Release, with its section of this changelog as notes.
- CI audits the workflows with zizmor, at a version pinned in `harness/requirements.txt` and updated by Dependabot.
- Pester tests of the script's functions (Proton VPN log, `qBittorrent.ini`, `.env`), run by the harness and CI.
- PSScriptAnalyzer checks every PowerShell file in the harness and CI.

## [1.0.0] - 2026-09-27

### 🚀 Added

- Sync of qBittorrent's listening port with the port forwarded by Proton VPN: written to `qBittorrent.ini` before
  starting qBittorrent when it is closed, changed live through the WebUI API when it is open.
- Binding of qBittorrent to the VPN network interface, so torrent traffic stops instead of leaking if the VPN drops.
- Fail-closed behaviour: no VPN, or no port reported within the last 90 seconds, means an error and qBittorrent is not
  started.
- WebUI API over HTTPS on `127.0.0.1` with certificate pinning, and an API key encrypted with Windows DPAPI.
- Background scheduled task every 5 minutes, under the user's account and without admin rights.
- Commands `-SyncOnly`, `-PauseOnError`, `-RegisterTask`, `-UnregisterTask`, `-ShowConfig`, `-ResetCredential` and
  `-NewCertificate`.

[Unreleased]: https://github.com/EudesRobin/qbit-proton-port/compare/1.1.1...HEAD
[1.1.1]: https://github.com/EudesRobin/qbit-proton-port/compare/1.1.0...1.1.1
[1.1.0]: https://github.com/EudesRobin/qbit-proton-port/compare/1.0.3...1.1.0
[1.0.3]: https://github.com/EudesRobin/qbit-proton-port/compare/1.0.2...1.0.3
[1.0.2]: https://github.com/EudesRobin/qbit-proton-port/compare/1.0.1...1.0.2
[1.0.1]: https://github.com/EudesRobin/qbit-proton-port/compare/1.0.0...1.0.1
[1.0.0]: https://github.com/EudesRobin/qbit-proton-port/releases/tag/1.0.0
