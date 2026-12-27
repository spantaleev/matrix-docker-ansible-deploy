<!--
SPDX-FileCopyrightText: 2026 Boris Stäheli

SPDX-License-Identifier: AGPL-3.0-or-later
-->

# Setting up Threema bridging (optional)

The playbook can install and configure [matrix-threema-bridge](https://github.com/bstaeheli/matrix-threema-bridge) for you, for bridging to [Threema](https://threema.com/).

The bridge is built on the code of [Threema Desktop](https://github.com/threema-ch/threema-desktop) and connects to an existing Threema account as an additional device, next to the phone. It is an independent project, which is not affiliated with or endorsed by Threema GmbH.

See the project's [documentation](https://github.com/bstaeheli/matrix-threema-bridge/blob/main/README.md) to learn what it does and why it might be useful to you.

## Prerequisites

### Check the server's architecture

The bridge is only available for the `amd64` architecture. The playbook cannot [self-build](self-building.md) it for other architectures, and refuses to install it on them.

### Use Postgres

The playbook configures the bridge to use its integrated Postgres server, which is enabled by default. Running this bridge with SQLite is not supported by the playbook.

### Know the limitations

- **The bridge does not support encrypted Matrix rooms**. The chat with the bridge's bot and all rooms created by the bridge need to stay unencrypted, so your homeserver stores the bridged messages in plain text. The playbook's `matrix_bridges_encryption_enabled` setting has no effect on this bridge. With Synapse, keep `matrix_synapse_encryption_enabled_by_default_for_room_type` at its default value (`off`), so that new rooms are not encrypted automatically.
- **Chats on a bridged account do not use Threema's Perfect Forward Secrecy**. As with Threema Desktop, your contacts see a notice about this in their chat with you.

See the project's [list of features and limitations](https://github.com/bstaeheli/matrix-threema-bridge/blob/main/docs/FEATURES.md) for details.

### Enable Appservice Double Puppet (optional)

If you want what you do in the Threema app on your phone (sending messages, reacting, reading) to appear in Matrix as done by your own Matrix user, you need to have enabled the [Appservice Double Puppet](configuring-playbook-appservice-double-puppet.md) service for this playbook. The bridge uses it automatically, if it is enabled.

## Adjusting the playbook configuration

To enable the bridge, add the following configuration to your `inventory/host_vars/matrix.example.com/vars.yml` file:

```yaml
matrix_bridge_threema_enabled: true

# Generate a strong password (e.g. `openssl rand -hex 32`) and do not change it later.
matrix_bridge_threema_key_storage_password: ''
```

⚠️ **Warning**: the key storage password encrypts the Threema keys of all accounts paired with the bridge. Keep a backup of it. If you lose or change it, the bridge can no longer open these accounts, and all users need to [pair](#usage) them again.

The keys themselves are stored in the `/matrix/threema-bridge/profiles` directory on the server, not in the Postgres database. Include this directory in your backups and protect it, because together with the password it gives access to the paired Threema accounts.

### Restrict who can use the bridge (optional)

By default, all users of your homeserver can use the bridge. To restrict it to certain users, add the following configuration to your `vars.yml` file:

```yaml
matrix_bridge_threema_allowed_users:
  - "@alice:example.com"
  - "@bob:example.com"
```

### Extending the configuration

There are some additional things you may wish to configure about the bridge.

Take a look at:

- `roles/custom/matrix-bridge-threema/defaults/main.yml` for some variables that you can customize via your `vars.yml` file
- `roles/custom/matrix-bridge-threema/templates/config.yaml.j2` for the bridge's default configuration. You can override settings (even those that don't have dedicated playbook variables) using the `matrix_bridge_threema_configuration_extension_yaml` variable

For example, after certain bridge updates, starting an account with a large message history can take several minutes. If it does not finish within the bridge's default limit of 300 seconds, you can raise the limit:

```yaml
matrix_bridge_threema_configuration_extension_yaml: |
  threema:
    worker_startup_timeout_seconds: 900
```

## Installing

After configuring the playbook, run it with [playbook tags](playbook-tags.md) as below:

<!-- NOTE: let this conservative command run (instead of install-all) to make it clear that failure of the command means something is clearly broken. -->
```sh
ansible-playbook -i inventory/hosts setup.yml --tags=setup-all,start
```

The shortcut commands with the [`just` program](just.md) are also available: `just install-all` or `just setup-all`

`just install-all` is useful for maintaining your setup quickly ([2x-5x faster](../CHANGELOG.md#2x-5x-performance-improvements-in-playbook-runtime) than `just setup-all`) when its components remain unchanged. If you adjust your `vars.yml` to remove other components, you'd need to run `just setup-all`, or these components will still remain installed. Note these shortcuts run the `ensure-matrix-users-created` tag too.

## Usage

To use the bridge, start a chat with `@threemabot:example.com` (where `example.com` is your base domain, not the `matrix.` domain). If your client creates an encrypted room, the bot leaves it and invites you to an unencrypted one. Continue there.

Send `!threema pair` and scan the QR code that the bot sends you with the Threema app on your phone (**Settings** → **Threema 2.0 for Desktop (Beta)** → **Add device**). Pairing itself does not create any rooms. The room for a conversation appears when a contact sends the first new message there. Older messages are not bridged.

Send `!threema help` to see the available commands. See the project's [user guide](https://github.com/bstaeheli/matrix-threema-bridge/blob/main/docs/USER_GUIDE.md) for details.

If an account can no longer be opened (e.g. because the key storage password was lost), send `!threema unpair`, then pair it again.

## Troubleshooting

As with all other services, you can find the logs in [systemd-journald](https://www.freedesktop.org/software/systemd/man/systemd-journald.service.html) by logging in to the server with SSH and running `journalctl -fu matrix-threema-bridge`.

### The bridge does not run after stopping and starting Synapse

The bridge's service depends on the homeserver's service. If you stop Synapse manually (`systemctl stop matrix-synapse`), the bridge stops as well, but starting Synapse does not start the bridge again. Start it too:

```sh
systemctl start matrix-synapse
systemctl start matrix-threema-bridge
```

If you use `systemctl restart matrix-synapse` instead, the bridge restarts by itself.

### Increase logging verbosity

The default logging level for this component is `info`. If you want to increase the verbosity, add the following configuration to your `vars.yml` file and re-run the playbook:

```yaml
# Valid values: fatal, error, warn, info, debug, trace
matrix_bridge_threema_logging_level: debug
```
