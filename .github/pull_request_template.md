## Context

<!-- The problem or need this pull request answers, in one to three sentences; related issues or pull requests (#n). -->

## Changes

- <!-- A significant change, as seen by someone who runs the script. -->

## Verification

<!-- Remove a box whose point doesn't apply to this change; the harness box always applies. Tick a kept box only once
its point was actually verified: an empty box means applicable but not done, and "Details" says why. -->

- [ ] `.\harness\Invoke-Harness.ps1` exits 0
- [ ] `.\Sync-QbitProtonPort.ps1 -SyncOnly` run against the real Proton VPN and qBittorrent, and without `-SyncOnly` if
  the launch path changed
- [ ] Every added or modified check or unit test seen failing first on a broken case
- [ ] Failure cases and user scenarios of `docs/HARNESS.md` run, for the paths this change touches
- [ ] README, `AGENTS.md` and `docs/` updated for any changed behaviour, parameter, setting, message or file location
- [ ] Entry added under `[Unreleased]` in `CHANGELOG.md`
- [ ] CI seen passing on this pull request (workflow changed)

Validated trials:

- <!-- A case tried for real and approved by the user, with its result. Remove this list when there is none. -->

Details:

- <!-- Command run or real test, and the result observed. -->
