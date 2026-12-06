# Security

Part of the [user documentation](../../README.md#documentation).

- **API key.**
    - It is sent in the `Authorization: Bearer` header, to `127.0.0.1` only.
    - The local copy in `secret.xml` is encrypted with Windows DPAPI, so it is useless on another account or PC.
    - It is never logged and never committed.
- **HTTPS with pinning.**
    - The script trusts only the exact certificate whose SHA-256 is in `.env`, not the Windows certificate store.
    - If another program answers on the port with a different certificate, the connection is refused before the key is
      sent.
- **Private key.** It sits in `%APPDATA%\qBittorrent\ssl\`, readable only by your account and SYSTEM.
- **Execution policy.** The scheduled task runs under your normal account, without admin rights, and doesn't bypass the
  PowerShell execution policy.
- **Fail closed.** If Proton VPN is off or exposes no fresh port, the script stops with an error and doesn't start
  qBittorrent. qBittorrent is bound to the VPN network interface, so its traffic stops instead of leaking if the VPN
  drops.
- **Known limit.** qBittorrent itself stores the API key in plain text in `qBittorrent.ini`. Any program running under
  your account can read it; this is outside the script's control.
- **Local files.** `.env`, `secret.xml` and the logs are stored in `%LOCALAPPDATA%\qbit-proton-port\`, outside the
  repository and outside any synced folder. `.env` holds no secret, only the port and the certificate fingerprint. The
  repository also git-ignores these names and certificate files as a safety net.
