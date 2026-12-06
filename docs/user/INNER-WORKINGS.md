# Inner workings

Part of the [user documentation](../../README.md#documentation).

- **Port source.** Proton VPN logs the forwarded port about every 10 seconds in
  `%LOCALAPPDATA%\Proton\Proton VPN\Logs\client-logs.txt`. The script accepts a port only if it was reported within the
  last 90 seconds and the VPN hasn't disconnected since. A future Proton VPN update that changes this log format would
  break detection; the script then fails safely with an error.
- **qBittorrent closed.** The script edits `Session\Port` in `%APPDATA%\qBittorrent\qBittorrent.ini`, keeping a one-time
  backup in `qBittorrent.ini.bak`, then starts qBittorrent minimized. It waits up to 30 seconds for the API, then
  continues as below.
- **qBittorrent open.** It reads the settings through `/api/v2/app/preferences`. If needed, it changes the listening
  port and binds qBittorrent to the `VPN_INTERFACE` adapter, found through `/api/v2/app/networkInterfaceList`, with
  `/api/v2/app/setPreferences`. It then reads the settings again to confirm they were applied.
