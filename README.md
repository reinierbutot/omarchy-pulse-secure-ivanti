# Pulse Secure — Omarchy bar widget

Pulse Secure / Ivanti VPN for the Omarchy bar. Click the icon, sign in once, and the panel shows live tunnel status for that account.

> [!IMPORTANT]
> This is an unofficial community plugin. It is not affiliated with, sponsored by, or endorsed by Ivanti or Pulse Secure.

This is not a generic WireGuard / OpenVPN / Tailscale widget. It drives Ivanti's `pulselauncher`.

## Requirements

- [Omarchy](https://omarchy.org/) with the Quickshell bar
- Pulse Secure / Ivanti client, with `pulselauncher` at `/opt/pulsesecure/bin/pulselauncher`
- `secret-tool` (libsecret) so the password can live in the system keyring

## Install

```sh
omarchy plugin add https://github.com/reinierbutot/omarchy-pulse-secure-ivanti.git --enable
```

The widget lands on the right of the bar. Move it with `omarchy bar move reinier.pulse-secure-ivanti --section right`.

## Sign in

The first click opens a sign-in form. Fill in:

| Field | Meaning |
|---|---|
| **Name** | Label in the panel, e.g. `Work` |
| **Server** | Pulse URL, e.g. `vpn.example.com/gateway` |
| **Username** | Pulse username |
| **Password** | Pulse password |

Sign in stores the name, server, and username in `~/.config/omarchy/shell.json`. The password goes in the keyring under this plugin and that server, never in the config file.

After that, the panel title, connect button, and status rows use the name you gave. Connect, disconnect, or right-click the bar icon to toggle.

**Change account** reopens the form (pre-filled). **Sign out** disconnects, drops the saved password, and returns to the empty form.

## Settings

| Setting | Default | Meaning |
|---|---|---|
| `connectionName` | _(empty)_ | Display name from sign-in |
| `server` | _(empty)_ | Pulse server URL |
| `username` | _(empty)_ | Pulse username |
| `refreshIntervalSec` | 5 | How often the helper re-reads tunnel state |

Password is not a widget setting.

## Remove

```bash
omarchy plugin remove reinier.pulse-secure-ivanti
```

Optionally clear the keyring entry:

```bash
secret-tool clear plugin reinier.pulse-secure-ivanti server <your-server>
```

## License

[MIT](LICENSE)

## Credits and trademarks

- Pulse Secure, Pulse Connect Secure, and Ivanti are trademarks or registered trademarks of Ivanti, Inc. in the United States and/or other countries. This project is an unofficial community plugin and is not affiliated with, sponsored by, or endorsed by Ivanti or Pulse Secure.
- The bar and panel mark is Twemoji 🫴 (U+1FAF4), [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/).

Marketplace approval lists the plugin; it is not a security review. Review the source and the documented commands before installing it.
