# Sway session services under systemd

This document describes how the NixOS Sway hosts in this repository run their
session daemons under the systemd user manager. The scope is Sway on the NixOS
hosts. Niri and the Arch configurations are separate.

## Goals

- Tie the lifetime of session daemons to the Sway session.
- Restart Waybar automatically while the Sway session remains active.
- Stop Sway services on both normal Sway exit and compositor failure.
- Avoid starting Sway services from a Niri session.
- Keep application configuration in the dotfiles, while Nix owns packages and
  service lifecycle.

Sway itself is not a systemd service. It is still started by the display
manager or from a terminal.

## Session ownership

`graphical-session.target` is the common parent for graphical sessions, not a
marker for a particular compositor. Both `sway-session.target` and
`niri-session.target` bind to it. Starting a session target can therefore start
the parent, while stopping the session target leaves the parent alone.

A service that is wanted by `graphical-session.target` can be started by either
compositor, and may remain active after Sway stops. Sway-specific units must
therefore use `sway-session.target` as their only session target.

```mermaid
flowchart TD
    family["graphical-session.target"]
    sway["sway-session.target"]
    niri["niri-session.target"]

    sway -->|"BindsTo"| family
    niri -->|"BindsTo"| family

    subgraph sway_units["Sway-owned units"]
        waybar["waybar.service"]
        fcitx["fcitx5-daemon.service"]
        swayidle["swayidle.service"]
        clipman["clipman.service"]
        kanshi["kanshi.service"]
        gestures["libinput-gestures.service"]
        watch["sway-session-watch.service"]
    end

    sway -->|"WantedBy, After"| waybar
    sway -->|"WantedBy, After"| fcitx
    sway -->|"WantedBy, After"| swayidle
    sway -->|"WantedBy, After"| clipman
    sway -->|"WantedBy, After"| kanshi
    sway -->|"WantedBy, After"| gestures
    sway -->|"WantedBy, After"| watch

    waybar -->|"PartOf"| sway
    fcitx -->|"PartOf"| sway
    swayidle -->|"PartOf"| sway
    clipman -->|"PartOf"| sway
    kanshi -->|"PartOf"| sway
    gestures -->|"PartOf"| sway
    watch -->|"PartOf"| sway

    niri_kanshi["kanshi-niri.service"]
    niri -->|"WantedBy"| niri_kanshi
```

`WantedBy` starts a unit with the Sway target. `PartOf` propagates a stop to the
unit. Both are needed: `WantedBy` alone does not stop anything when the target
stops. `After` only orders startup.

Shared session infrastructure, such as the polkit agent, is deliberately not
shown and is not converted by this setup.

## Unit responsibilities

All Sway units are declared in
[`nixos/sway/home-services.nix`](../nixos/sway/home-services.nix), apart from
the laptop-only gesture service in
[`nixos/sway/home-gestures.nix`](../nixos/sway/home-gestures.nix).

| Unit | Session lifecycle | Restart policy | Notes |
|---|---|---|---|
| `waybar.service` | `WantedBy`, `PartOf`, `After` Sway target | `always`, 2 seconds | No start-rate limit while the session is active |
| `fcitx5-daemon.service` | `WantedBy`, `PartOf`, `After` Sway target | `on-failure`, 2 seconds | Fcitx XDG Autostart is hidden |
| `swayidle.service` | `WantedBy`, `PartOf`, `After` Sway target | `always` | Keeps spawned screen lockers alive across restarts |
| `clipman.service` | `WantedBy`, `PartOf`, `After` Sway target | `on-failure` | Runs `wl-paste --watch` with `--no-persist` |
| `kanshi.service` | `WantedBy`, `PartOf`, `After`, `Requires` Sway target | `always` | Reads the shared Kanshi dotfile configuration |
| `libinput-gestures.service` | `WantedBy`, `PartOf`, `After` Sway target | `on-failure`, 2 seconds | Laptop only; needs the user to have input-device access |
| `sway-session-watch.service` | `WantedBy`, `PartOf`, `After` Sway target | None | Observes the Sway IPC connection and stops the target |

The Waybar, fcitx5, swayidle, clipman, and Kanshi units are created through
their existing Home Manager modules and then adjusted where needed. Waybar
keeps reading `~/.config/waybar`; enabling Home Manager's service does not
replace that configuration with generated settings.

The Kanshi profile file remains in
[`dotfiles/sway/kanshi/config`](../dotfiles/sway/kanshi/config). The Niri unit
for Kanshi stays separate, so one unit is never started by both session
targets.

## Starting a session

The NixOS `programs.sway` module provides the Sway-session target and startup
integration. The Sway configuration includes its generated
`/etc/sway/config.d/nixos.conf` file.

```mermaid
sequenceDiagram
    autonumber
    participant Sway
    participant Hook as NixOS Sway integration
    participant Systemd as systemd --user
    participant Units as Sway units

    Sway->>Hook: execute generated startup commands
    Hook->>Systemd: import Wayland, Sway, and desktop environment
    Hook->>Systemd: start sway-session.target
    Systemd->>Units: start WantedBy units after the target
    Systemd->>Units: start sway-session-watch.service
    Units-->>Sway: connect to Sway IPC when required
```

The environment import must happen before the target is started. Services
receive the systemd user manager's environment when they start, and some units
use `ConditionEnvironment=WAYLAND_DISPLAY`; starting them without the imported
environment can cause them to be skipped for the session.

Starting a session target may also activate `graphical-session.target` because
of the `BindsTo` relationship. That is expected. It is not how the Sway daemons
are selected: no Sway-specific unit is installed as a wanted unit of that
shared target.

## Stopping after exit or failure

NixOS's generated Sway integration stops `sway-session.target` during a normal
shutdown. A crash does not deliver that shutdown event reliably, so
`sway-session-watch.service` observes the Sway IPC connection instead.

```mermaid
sequenceDiagram
    participant Sway
    participant Watch as sway-session-watch.service
    participant Systemd as systemd --user
    participant Units as Sway units

    alt Normal shutdown
        Sway->>Watch: shutdown event
    else Crash or connection loss
        Sway--xWatch: IPC connection closes
    end
    Watch->>Systemd: stop --no-block sway-session.target
    Systemd->>Units: stop because of PartOf
    Note over Units: Restart= does not apply to this stop
```

The watcher is a systemd unit rather than a child process of Sway, so the
cleanup does not depend on the compositor shutting down in an orderly way. It
uses `--no-block` because the stop transaction also stops the watcher itself.
It has no restart policy.

Only `sway-session.target` is stopped. The shared
`graphical-session.target` is not stopped, avoiding interference with another
session's target or with shared session services.

## Restart behaviour

Waybar is the service that should recover from any unexpected exit while the
Sway session is still active.

```mermaid
flowchart LR
    active["Sway session active"]
    active -->|"Waybar process exits"| restart["Restart=always"]
    restart -->|"wait 2 seconds"| active
    active -->|"explicit stop or target stop"| stopped["Stopped; no restart"]
```

`Restart=always` applies when the process exits, including a clean exit.
Systemd does not apply it when the unit is explicitly stopped or when a
`PartOf` dependency stops it. This is what prevents Waybar from restarting
after Sway has ended.

Waybar's start-rate limit is disabled so a transient failure cannot exhaust a
retry budget for the rest of the session. The two-second delay keeps a broken
configuration from becoming a tight loop. Other units use their module's
restart policy or `Restart=on-failure`, as listed above.

## Niri boundary

At the time of writing, Niri still starts Waybar and most other session
programs directly from its configuration. Niri's Waybar uses a different
configuration file and is not a systemd unit. Since the Sway units are attached
only to `sway-session.target`, starting Niri does not start them.

Kanshi is the exception: Niri has its own `kanshi-niri.service`, which remains
bound to the Niri session target. Both sessions read the same dotfile
configuration, but their services have different owners.

If Niri services are migrated later, each session should get its own unit
names and bind them to `niri.service`, rather than adding them to the Sway
target or sharing one unit across both session targets. Niri's own `niri.service`
and `niri-session` integration already manage the compositor and its
environment.

## Things that are not services

- Sway itself remains launched by the display manager or a terminal.
- Waypaper and `swaybg` remain a one-shot startup action. Waypaper selects a
  wallpaper and replaces `swaybg` when the wallpaper changes, so supervising
  only Waypaper would not supervise the actual background process.
- Launchers, screenshot commands, and other commands that run only on demand
  are not units.

## Operating the session

Inspect the session target and its services:

```bash
systemctl --user status sway-session.target
systemctl --user list-dependencies sway-session.target
systemctl --user status waybar fcitx5-daemon swayidle clipman kanshi
```

Inspect service output:

```bash
journalctl --user -u waybar -b
journalctl --user -u libinput-gestures -b
```

Restart or stop a service through systemd instead of killing processes by name:

```bash
systemctl --user restart waybar
systemctl --user stop libinput-gestures
```

`libinput-gestures` also needs access to input devices. NixOS grants that
through the user's `input` group membership. A systemd user manager captures
the user's supplementary groups when the login session starts, so a newly
added group requires a full logout and login before the service can use it.

Only one Sway session per user is the supported case. Starting Sway and Niri
at the same time would mean two graphical sessions and is outside this
arrangement.
