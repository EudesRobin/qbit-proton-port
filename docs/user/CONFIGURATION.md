# Configuration

Part of the [user documentation](../../README.md#documentation). The steps cited are those of the
[README setup](../../README.md#setup-about-5-minutes-once).

## Settings

The settings are in `%LOCALAPPDATA%\qbit-proton-port\.env`, copied from `.env.example` in step 4. If that file is
missing, the first run creates it from the template and asks you to fill it in.

| Setting            | Meaning                                                                   | Default                                        |
|--------------------|---------------------------------------------------------------------------|------------------------------------------------|
| `QBIT_API_PORT`    | qBittorrent WebUI port (step 3)                                           | *(empty, required)*                            |
| `QBIT_CERT_SHA256` | Fingerprint of the WebUI certificate, filled in by step 5                 | *(empty, required)*                            |
| `QBIT_PATH`        | Path to `qbittorrent.exe`                                                 | `C:\Program Files\qBittorrent\qbittorrent.exe` |
| `VPN_INTERFACE`    | Name of the Proton VPN network adapter (`Get-NetAdapter` while connected) | `ProtonVPN`                                    |

## Data folder

Your settings, API key and logs are kept outside the script folder, in `%LOCALAPPDATA%\qbit-proton-port\`. That folder
is private to your account and not synced, so updating or re-cloning the script never touches them. To store these
files elsewhere, set the environment variable `QBIT_PROTON_PORT_HOME` to another folder. `-ShowConfig` prints the paths
in use.

The script folder itself belongs in a local folder that is not synced to the cloud: the scheduled task runs the script
every few minutes, so nobody else should be able to change it.

## Certificate

`-NewCertificate` creates a certificate valid for 2 years in `%APPDATA%\qBittorrent\ssl\`, readable only by your
account, and writes its fingerprint to `.env`. You get a warning 30 days before it expires: run `-NewCertificate` again,
then redo the qBittorrent part of step 5.

## Shortcut and scheduled task

- `-NewShortcut` creates `qBittorrent (Proton VPN)` on your desktop, with qBittorrent's icon, replacing a shortcut of
  that name. Its window closes by itself unless something went wrong; then it stays open until you press Enter.
- `-RegisterTask` runs `-SyncOnly` every 5 minutes while you are logged on, for when Proton VPN reconnects and changes
  the port. `-UnregisterTask` removes it.

Both run the script with the PowerShell you run the command from, through a path that survives its updates: its install
folder, or for the Microsoft Store version, its `pwsh.exe` alias in `%LOCALAPPDATA%\Microsoft\WindowsApps`. After
installing PowerShell another way, run `-NewShortcut` and `-RegisterTask` again from the new one.

## Logs and exit codes

Each run is logged to `%LOCALAPPDATA%\qbit-proton-port\logs\sync.log`. Past 1 MB, the log is renamed `sync.log.1` and a
new one starts. Exit code 0 means success (synced, nothing to do, or command done); 1 means an error, and qBittorrent is
not started.

## Tested environment

Nothing else than the [requirements](../../README.md#requirements) needs to be installed: the script only uses tools
that ship with Windows (`icacls`, `conhost.exe`, `WScript.Shell`, and the `NetAdapter`, `ScheduledTasks` and `PKI`
modules). Git is optional: you can download a ZIP instead.

Tested on Windows 11 Pro 25H2 (build 26200) with PowerShell 7.6.6, Proton VPN 5.1.8 and qBittorrent 5.2.3.
