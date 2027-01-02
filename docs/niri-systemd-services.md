# Niri session services under systemd

This document describes how the NixOS Niri host in this repository runs its
session daemons under the systemd user manager. Sway is described in
[`sway-systemd-services.md`](sway-systemd-services.md).

## Goals

- Tie the lifetime of Niri session daemons to the Niri session.
- Start only Niri's units in a Niri session, and only Sway's in a Sway session.
- Restart long-running services while the session remains active.
- Stop the services when Niri exits normally or crashes.
- Keep application configuration in the dotfiles, while Nix owns packages and
  service lifecycle.

Niri itself is a systemd user service when it is started through
`niri-session`. The display-manager entry and `niri-session -l` both use that
script. Starting `niri` directly, or running `niri --session` without
`niri-session`, does not start `niri.service`, so the units described here are
not started.

## Session ownership

The niri package installs `niri.service`, and NixOS `programs.niri` makes it
available to the user manager. `niri-session` starts `niri.service`, which is
`Type=notify` and imports Niri's environment into the systemd user manager and
D-Bus before it becomes ready. `niri.service` binds to
`graphical-session.target`.

Niri-owned units are wanted by `niri.service`, not by
`graphical-session.target`. That target is shared with Sway, so a unit wanted
by it could be started by the other session.

```mermaid
flowchart TD
    family["graphical-session.target"]
    niri["niri.service"]

    niri -->|"BindsTo, Before"| family

    subgraph niri_units["Niri-owned units"]
        waybar["waybar-niri.service"]
        swayidle["swayidle-niri.service"]
        clipman["clipman-niri.service"]
        fcitx["fcitx5-niri.service"]
        kanshi["kanshi-niri.service"]
    end

    niri -->|"WantedBy, After"| waybar
    niri -->|"WantedBy, After"| swayidle
    niri -->|"WantedBy, After"| clipman
    niri -->|"WantedBy, After"| fcitx
    niri -->|"WantedBy, After"| kanshi

    waybar -->|"PartOf"| niri
    swayidle -->|"PartOf"| niri
    clipman -->|"PartOf"| niri
    fcitx -->|"PartOf"| niri
    kanshi -->|"PartOf"| niri
```

Every Niri unit also has `PartOf=graphical-session.target` and
`ConditionEnvironment=WAYLAND_DISPLAY`. Starting the unit is tied to
`niri.service`, while stopping also follows `graphical-session.target`.

`WantedBy` starts a unit with `niri.service`. `PartOf` propagates a stop to the
unit. `After` only orders startup. The Niri units are ordered after both
`niri.service` and `graphical-session.target`, so they start after the
compositor is ready and has imported environment variables such as
`WAYLAND_DISPLAY` and `NIRI_SOCKET`.

The extra `PartOf=graphical-session.target` is what makes crash cleanup
reliable. If niri crashes, `niri.service` has already failed; `niri-session`
then starts `niri-shutdown.target`, which stops `graphical-session.target`.
That stop propagates to the Niri units. There is no separate watcher unit,
because Niri is already supervised by systemd and its launcher performs this
cleanup.

Earlier revisions of this repository defined a custom `niri-session.target`
and started it from `spawn-at-startup`. That target is gone. `niri-session` is
the upstream launcher script, and `niri.service` is the session unit.

## Unit responsibilities

All Niri units are declared in
[`nixos/niri/home-services.nix`](../nixos/niri/home-services.nix).

| Unit | Restart policy | Notes |
|---|---|---|
| `waybar-niri.service` | `always`, 2 seconds | Start-rate limit disabled; reads `~/.config/niri/waybar` |
| `swayidle-niri.service` | `always` | Runs `swayidle -w before-sleep` with the same screen lock command as Sway |
| `clipman-niri.service` | `on-failure` | Runs `wl-paste --watch clipman store --no-persist` |
| `fcitx5-niri.service` | `on-failure`, 2 seconds | Uses the Home Manager fcitx5 package with its configured addons |
| `kanshi-niri.service` | `always` | Reads the shared `~/.config/kanshi/config` |

The Niri and Sway units are intentionally separate. Waybar uses different
configuration files in the two sessions, and the other daemons must not be
shared between session targets. The unit name suffix keeps Niri ownership
distinct from Sway's `waybar.service`, `swayidle.service`, `clipman.service`,
`fcitx5-daemon.service`, and `kanshi.service`.

Fcitx5 has an XDG autostart entry, and Niri starts
`xdg-desktop-autostart.target` through its service. The entry is hidden in
`nixos/sway/home-services.nix`, so neither session starts a second fcitx5
process in addition to its own service.

## Starting a session

`niri-session` imports the login environment and starts `niri.service`. Niri
then takes over importing its Wayland and Niri environment variables before
the units are started.

```mermaid
sequenceDiagram
    autonumber
    participant Session as niri-session
    participant Systemd as systemd --user
    participant Niri as niri.service
    participant Units as Niri units

    Session->>Systemd: start niri.service and wait
    Systemd->>Niri: start niri --session
    Niri->>Systemd: import WAYLAND_DISPLAY, NIRI_SOCKET, and other variables
    Niri-->>Systemd: ready (Type=notify)
    Systemd->>Units: start WantedBy units after niri.service
```

The environment import must happen before the units start. Services receive
the systemd user manager's environment, and some units use
`ConditionEnvironment=WAYLAND_DISPLAY`. `niri.service` becoming active with
`Type=notify` is the readiness point that orders this correctly.

Starting a session target also activates `graphical-session.target` through
`niri.service`'s `BindsTo` relationship. That is expected and is not how the
Niri daemons are selected; no Niri-owned unit is installed as a wanted unit of
that shared target.

## Stopping after exit or failure

`niri-session` waits for `niri.service` and then starts `niri-shutdown.target`
when the compositor ends. The shutdown target stops
`graphical-session.target`, and `PartOf` stops the Niri units. This path is the
same for a normal exit and for a compositor crash.

```mermaid
sequenceDiagram
    participant Niri as niri compositor
    participant Session as niri-session
    participant Shutdown as niri-shutdown.target
    participant Systemd as systemd --user
    participant Units as Niri units

    alt Normal exit
        Niri-->>Session: niri.service ends
    else Crash or failure
        Niri--xSession: niri.service fails
    end
    Session->>Shutdown: start niri-shutdown.target
    Shutdown->>Systemd: stop graphical-session.target
    Systemd->>Units: stop because of PartOf
    Note over Units: Restart= does not apply to this stop
```

An explicit `systemctl --user stop niri.service` also stops the units because
they are additionally `PartOf=niri.service`. Only Niri-owned units are
stopped. The shared `graphical-session.target` is not stopped merely by a
normal Niri unit shutdown; `niri-session`'s shutdown target is what ends the
graphical session.

The compositor process ending is observed by systemd directly. This differs
from Sway, which is not itself a service and therefore needs the separate
`sway-session-watch.service` to notice that its IPC connection has closed.

## Restart behaviour

Waybar recovers from any exit while the Niri session is active. Its
`StartLimitIntervalSec` is disabled so a transient failure cannot exhaust a
retry budget for the rest of the session, and the two-second delay prevents a
broken configuration from becoming a tight loop.

Swayidle and Kanshi use `Restart=always`. Clipman and Fcitx5 use
`Restart=on-failure`; Fcitx5 waits two seconds between attempts. Systemd does
not apply a restart policy when a unit is explicitly stopped or when a
`PartOf` dependency stops it. This is what prevents services from restarting
after Niri has ended.

## Sway boundary

Sway's units stay attached only to `sway-session.target`. Niri's units are
attached to `niri.service`, and Niri does not start `sway-session.target`.
Starting or stopping one compositor therefore does not start or stop the
other session's units.

Both sessions read shared dotfiles such as the Kanshi profile, and both use
the shared `graphical-session.target`. Unit ownership is still per compositor:
use a Niri-specific unit name and bind it to `niri.service` rather than adding
it to the Sway target or sharing one unit across both sessions.

Only one graphical session per user is supported. Starting Sway and Niri at
the same time is outside this arrangement.

## Things that are not services

- Niri itself is started by `niri-session`; it is not a unit created by this
  repository.
- Waypaper and `swaybg` remain a one-shot startup action in
  [`dotfiles/niri/config.kdl`](../dotfiles/niri/config.kdl). Waypaper selects a
  wallpaper and replaces `swaybg` when the wallpaper changes, so supervising
  only Waypaper would not supervise the actual background process.
- Launchers, screenshot commands, and other commands that run only on demand
  are not units.
- `libinput-gestures` remains Sway-only; the Niri configuration does not use
  it.

## Operating the session

Inspect the compositor service and its units:

```bash
systemctl --user status niri.service
systemctl --user list-dependencies niri.service
systemctl --user status waybar-niri swayidle-niri clipman-niri fcitx5-niri kanshi-niri
```

Inspect service output:

```bash
journalctl --user -u waybar-niri -b
journalctl --user -u fcitx5-niri -b
```

Restart or stop a service through systemd instead of killing processes by name:

```bash
systemctl --user restart waybar-niri
systemctl --user stop clipman-niri
```

Check that Niri imported the session environment:

```bash
systemctl --user show-environment | grep -E 'WAYLAND_DISPLAY|NIRI_SOCKET'
```
