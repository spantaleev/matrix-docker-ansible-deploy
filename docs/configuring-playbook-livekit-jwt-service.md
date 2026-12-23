<!--
SPDX-FileCopyrightText: 2025 - 2026 Slavi Pantaleev

SPDX-License-Identifier: AGPL-3.0-or-later
-->

# Setting up LiveKit JWT Service (optional)

The playbook can install and configure [LiveKit JWT Service](https://github.com/element-hq/lk-jwt-service/) for you.

This is a helper component which is part of the [Matrix RTC stack](configuring-playbook-matrix-rtc.md) that allows [Element Call](configuring-playbook-element-call.md) to integrate with [LiveKit Server](configuring-playbook-livekit-server.md).

💡 LiveKit JWT Service is automatically installed and configured when either [Element Call](configuring-playbook-element-call.md) or the [Matrix RTC stack](configuring-playbook-matrix-rtc.md) is enabled, so you don't need to do anything extra.

Take a look at:

- `roles/custom/matrix-livekit-jwt-service/defaults/main.yml` for some variables that you can customize via your `vars.yml` file
- `roles/custom/matrix-livekit-jwt-service/templates/env.j2` for the component's default configuration.

## Stable MatrixRTC transport

When [Synapse](configuring-playbook-synapse.md) or [Tuwunel](configuring-playbook-tuwunel.md) is your homeserver, the playbook registers LiveKit JWT Service as an application service of the homeserver. This enables the stable MatrixRTC LiveKit transport (`m.livekit`): clients request call tokens through your homeserver, which forwards these requests to LiveKit JWT Service.

Synapse advertises the stable endpoints in `/_matrix/client/versions` when the playbook manages this registration. If you register an external LiveKit JWT Service manually, set `matrix_synapse_matrix_rtc_advertise_msc4195_stable: true` once the service is on version 0.10.0 or later.

Synapse and Tuwunel installations advertise the stable transport through the homeserver and keep the public JWT endpoint in `/.well-known/matrix/client` for older clients. Tuwunel also advertises a homeserver-mediated `livekit` transport ahead of the legacy endpoint for clients such as Element Call 0.28.1 and 0.28.2.

On Tuwunel, this integration uses the homeserver's `appservice_dir` for the managed registration. If you already load registration files through that setting, move them to [inline or admin-managed registrations](https://matrix-construct.github.io/tuwunel/appservices.html). Remove any existing manual registration that claims `rtc/livekit`.

The application service covers all local users (non-exclusively). LiveKit JWT Service uses it to check that callers are joined to the room, and to manage delayed leave events on their behalf. Users who aren't joined to the room don't get tokens.

If you install services selectively (e.g. `just install-service synapse` or `just install-service tuwunel`), run a full installation (`just install-all` or `just setup-all`) when you first enable the Matrix RTC stack or change the registration, so that both the homeserver and LiveKit JWT Service pick it up.

## Federated calls and trusted homeservers

Users from your own homeserver may publish audio, video, or screen shares on your SFU. By default, other federated users only receive media here and publish on their own homeserver's SFU, using clients with multi-SFU support. See [upstream's explanation](https://github.com/element-hq/lk-jwt-service/issues/238#issuecomment-5709655222).

Current Element Call supports this in its `compatibility` mode using the existing JWT endpoint. Older clients, clients configured to use a single SFU, and callers without their own SFU may join but be unable to publish media.

With the [stable transport](#stable-matrixrtc-transport), requests arrive through your homeserver. To allow joined users from another trusted homeserver to publish on your SFU, add the following configuration to your `inventory/host_vars/matrix.example.com/vars.yml` file:

```yaml
matrix_livekit_jwt_service_environment_variable_livekit_remote_can_publish_homeservers_list_custom:
  - example.org
```

Use `'*'` to allow all joined remote users to publish. Room membership is checked for every relayed request, including subscribers. Any joined user can cause an SFU room to be created. This setting does not affect clients using the legacy public JWT endpoint.

LiveKit JWT Service 0.11.0 dropped support for serving multiple homeservers. Each homeserver needs its own MatrixRTC integration for its users to start calls.

## Participant metadata permissions

Issued tokens deny participants permission to update their own name, metadata and attributes, following the upstream default since 0.10.0. If your clients need that permission, add the following configuration to your `inventory/host_vars/matrix.example.com/vars.yml` file:

```yaml
matrix_livekit_jwt_service_environment_variable_livekit_can_update_own_metadata: true
```

Data publishing follows media publishing permissions.
