# qbit-proton-port

<!-- @formatter:off -->
[![CI](https://github.com/EudesRobin/qbit-proton-port/actions/workflows/validate.yml/badge.svg?branch=main)](https://github.com/EudesRobin/qbit-proton-port/actions/workflows/validate.yml)
[![Dependabot Updates](https://github.com/EudesRobin/qbit-proton-port/actions/workflows/dependabot/dependabot-updates/badge.svg)](https://github.com/EudesRobin/qbit-proton-port/actions/workflows/dependabot/dependabot-updates)
<!-- @formatter:on -->

Keeps qBittorrent's listening port equal to the port forwarded by Proton VPN on Windows.

Proton VPN gives you a random forwarded port for P2P, and it changes each time you connect. Unless qBittorrent listens
on that exact port, other peers can't reach you. This script reads the current port from Proton VPN and sets it in
qBittorrent:

- if qBittorrent is **closed**, it writes the port to qBittorrent's settings and starts it minimized;
- if qBittorrent is **open**, it changes the port live, with no restart;
- if Proton VPN is **off or exposes no port**, it stops with an error and starts nothing.

It also binds qBittorrent to the VPN network interface, so torrent traffic stops instead of leaking if the VPN drops.

## Requirements

- Windows 11
- [PowerShell 7.3+](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) (`pwsh`),
  from the installer or the Microsoft Store. Windows PowerShell 5.1 is not enough.
- Proton VPN for Windows, on a plan that includes port forwarding
- qBittorrent 5.2 or later (for API keys)

## Setup (about 5 minutes, once)

### 1. Get the script

Clone the `main` branch (the latest release) into a local folder that is not synced to the cloud:

```powershell
git clone --branch main https://github.com/EudesRobin/qbit-proton-port.git C:\Tools\qbit-proton-port
```

Or download the source code ZIP of the latest release, read the script, then unblock it:
`Get-ChildItem C:\Tools\qbit-proton-port | Unblock-File`.

### 2. Proton VPN: turn on port forwarding

In Proton VPN's settings, turn **Port forwarding** on, then connect to a server marked with the P2P icon.

### 3. qBittorrent: enable the local Web API

The script changes the port through qBittorrent's Web API, kept private to your PC. In **Tools › Options › Web UI**:

| Setting                                        | Value                                                              |
|------------------------------------------------|--------------------------------------------------------------------|
| Web User Interface (Remote control)            | checked                                                            |
| IP address                                     | `127.0.0.1`, so it can't be reached from your network              |
| Port                                           | a port of your choice, **not** the default 8080 (e.g. `27183`)     |
| Password                                       | a strong password (the script doesn't use it, it uses the API key) |
| Bypass authentication for clients on localhost | **unchecked**                                                      |
| API key                                        | click to generate one, and keep it for step 6                      |

Click **Apply**.

### 4. Create your settings file

```powershell
cd C:\Tools\qbit-proton-port
$data = "$env:LOCALAPPDATA\qbit-proton-port"
New-Item -ItemType Directory $data -Force | Out-Null
Copy-Item .env.example "$data\.env"
notepad "$data\.env"
```

Set `QBIT_API_PORT` to the port chosen in step 3. The other [settings](docs/user/CONFIGURATION.md#settings) usually
keep their default.

### 5. Switch the API to HTTPS

```powershell
.\Sync-QbitProtonPort.ps1 -NewCertificate
```

This creates a certificate and writes its fingerprint to `.env`. Then, in **Tools › Options › Web UI**, check **Use
HTTPS instead of HTTP**, paste the **Certificate** and **Key** paths printed by the command, and click **Apply**.

### 6. First run

```powershell
.\Sync-QbitProtonPort.ps1
```

When asked, paste the API key from step 3: it is stored encrypted, for your Windows account only. You should see:

```
INFO  Proton VPN forwarded port: 51413.
INFO  qBittorrent updated: port 51413 on 'ProtonVPN'.
```

### 7. Optional: make it automatic

```powershell
.\Sync-QbitProtonPort.ps1 -NewShortcut    # desktop shortcut: sync, then start qBittorrent
.\Sync-QbitProtonPort.ps1 -RegisterTask   # re-sync every 5 minutes, for when Proton VPN reconnects
```

See [Shortcut and scheduled task](docs/user/CONFIGURATION.md#shortcut-and-scheduled-task) for the details.

## Usage

| Command                                                       | Effect                                                                                               |
|---------------------------------------------------------------|------------------------------------------------------------------------------------------------------|
| `.\Sync-QbitProtonPort.ps1`                                   | Sync the port, start qBittorrent if it's closed                                                      |
| `.\Sync-QbitProtonPort.ps1 -SyncOnly`                         | Sync only if qBittorrent is already open; if it's closed, do nothing (used by the task)              |
| `.\Sync-QbitProtonPort.ps1 -PauseOnError`                     | Same as the first line, but wait for Enter after an error so the window stays open (for shortcuts)   |
| `.\Sync-QbitProtonPort.ps1 -RegisterTask` / `-UnregisterTask` | Add or remove the 5-minute background task                                                           |
| `.\Sync-QbitProtonPort.ps1 -NewShortcut`                      | Create or update the desktop shortcut                                                                |
| `.\Sync-QbitProtonPort.ps1 -ShowConfig`                       | Show where the settings, API key, log and certificate are stored, and whether the task is registered |
| `.\Sync-QbitProtonPort.ps1 -ResetCredential`                  | Store a new API key (after regenerating it in qBittorrent)                                           |
| `.\Sync-QbitProtonPort.ps1 -NewCertificate`                   | Renew the certificate (you get a warning 30 days before it expires), then redo step 5 in qBittorrent |

Exit code 0 means success, 1 an error; see [Logs and exit codes](docs/user/CONFIGURATION.md#logs-and-exit-codes).

## Updating

Every release is listed in [CHANGELOG.md](CHANGELOG.md) and on the repository's Releases page. Before updating to a new
major version (`2.0.0`, `3.0.0`...), read its **💥 Upgrade** section: your setup needs a change. Then update your copy
with `git pull` on the `main` branch (`git switch main` first if your clone is on `develop`), or download the new ZIP
and unblock it as in [step 1](#1-get-the-script).

## Troubleshooting

Each run is logged to `%LOCALAPPDATA%\qbit-proton-port\logs\sync.log`. Every error and warning message, with its fix,
is listed in [Troubleshooting](docs/user/TROUBLESHOOTING.md).

## Security

- The API is reached at `127.0.0.1` only, over HTTPS pinned to your own certificate.
- The API key is stored encrypted with Windows DPAPI, and never logged.
- No VPN or no forwarded port means an error, and qBittorrent is not started.

The full model, with its known limit, is in [Security](docs/user/SECURITY.md).

## Documentation

| Document                                        | Contents                                                                     |
|-------------------------------------------------|------------------------------------------------------------------------------|
| [Configuration](docs/user/CONFIGURATION.md)     | Settings, data folder, certificate, shortcut and task, logs, tested versions |
| [Troubleshooting](docs/user/TROUBLESHOOTING.md) | Every error and warning message, with its fix                                |
| [Inner workings](docs/user/INNER-WORKINGS.md)   | Port detection, settings file edit, Web API calls                            |
| [Security](docs/user/SECURITY.md)               | API key, certificate pinning, private key, rights, fail closed, known limit  |
| [CHANGELOG.md](CHANGELOG.md)                    | Changes of each release                                                      |

## Contributing

Before committing a change, run `.\harness\Invoke-Harness.ps1`, and
[enable the git hooks](docs/CONTRIBUTING.md#git-hooks) once per clone. See [AGENTS.md](AGENTS.md) for the Definition of
Done, and [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) for commits, pull requests and releases.

## License

[MIT](LICENSE)
