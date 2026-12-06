# Troubleshooting

Part of the [user documentation](../../README.md#documentation).

Each run is logged to `%LOCALAPPDATA%\qbit-proton-port\logs\sync.log`. Messages are quoted by their fixed part; `...`
stands for a variable part such as a path or a number. The steps cited are those of the
[README setup](../../README.md#setup-about-5-minutes-once).

## Errors

Exit code 1, qBittorrent is not started.

| Message                                                                | Fix                                                                                                                                                                                           |
|------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Proton VPN is not running` / `Proton VPN is not connected`            | Start Proton VPN and connect to a P2P server                                                                                                                                                  |
| `Proton VPN exposes no forwarded port`                                 | Turn on port forwarding (step 2), or wait a few seconds after connecting                                                                                                                      |
| `Proton VPN log reports an invalid port`                               | Reconnect Proton VPN. If it persists, the log format may have changed                                                                                                                         |
| `Created ... from the template`                                        | The `.env` file was missing and has been created: edit it as in step 4, then continue with step 5                                                                                             |
| `Setting ... is missing or empty`                                      | Fill in that setting in `.env` (step 4 or 5)                                                                                                                                                  |
| `QBIT_API_PORT must be a port number`                                  | Set it in `.env` to the WebUI port of step 3, digits only                                                                                                                                     |
| `QBIT_CERT_SHA256 must be a SHA-256 fingerprint`                       | Run `-NewCertificate` again (step 5) rather than editing the value by hand                                                                                                                    |
| `WebUI API unreachable` + `WebUI is disabled`                          | Enable the Web UI in qBittorrent (step 3)                                                                                                                                                     |
| `WebUI API unreachable` + `WebUI port is ... but QBIT_API_PORT is ...` | Make `QBIT_API_PORT` in `.env` equal the WebUI port (step 3)                                                                                                                                  |
| `WebUI API unreachable` + `nothing listens on 127.0.0.1`               | qBittorrent is still starting, or its WebUI IP address is not `127.0.0.1` (step 3)                                                                                                            |
| `WebUI API timed out`                                                  | qBittorrent is busy or frozen: retry, or restart it                                                                                                                                           |
| `TLS handshake failed: HTTPS is probably not enabled`                  | Do the qBittorrent part of step 5                                                                                                                                                             |
| `certificate (...) doesn't match QBIT_CERT_SHA256`                     | The certificate was changed: run `-NewCertificate` and redo step 5                                                                                                                            |
| `qBittorrent rejected the API key`                                     | Run `-ResetCredential` with the current key                                                                                                                                                   |
| `API key not stored yet` (scheduled task)                              | Run the script once by hand to store the key                                                                                                                                                  |
| `Cannot decrypt ...secret.xml`                                         | The file comes from another account or PC: run `-ResetCredential`                                                                                                                             |
| `Empty API key, nothing saved`                                         | Paste the key when asked; an empty entry is rejected                                                                                                                                          |
| `qBittorrent API ... returned HTTP`                                    | Unexpected API error: check that qBittorrent is 5.2 or later                                                                                                                                  |
| `doesn't see a network interface named`                                | Fix `VPN_INTERFACE` in `.env` (adapter name while connected)                                                                                                                                  |
| `qBittorrent did not apply the settings`                               | qBittorrent refused the change: check its log, or set the port by hand                                                                                                                        |
| `qBittorrent not found`                                                | Fix `QBIT_PATH` in `.env`                                                                                                                                                                     |
| `qBittorrent settings not found`                                       | Start qBittorrent once by hand so it creates its settings file                                                                                                                                |
| `Cannot find a stable path to pwsh.exe`                                | `-NewShortcut` or `-RegisterTask` with the Microsoft Store PowerShell: in **Settings › Apps › Advanced app settings › App execution aliases**, turn on PowerShell, then run the command again |
| `Cannot restrict permissions`                                          | `-NewCertificate` couldn't secure the key folder; nothing was written. Check your rights on `%APPDATA%\qBittorrent`                                                                           |

## Warnings

The run continues.

| Message                                 | Meaning                                                                                                                                  |
|-----------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------|
| `WebUI certificate expires in ... days` | Run `-NewCertificate` and redo step 5 in qBittorrent                                                                                     |
| `not bound to the VPN interface yet`    | First launch only: qBittorrent may use all interfaces for a few seconds, until the script binds it to the VPN. The binding is then saved |
| `Proton reports different ports`        | Proton gave different public and private ports, which is unexpected; the public one is used                                              |
