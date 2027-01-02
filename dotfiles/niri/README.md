# Niri Config

## Launch

```bash
niri-session -l
```

## Key Bindings

- `mod` → Super key
- **mod + Return** — terminal
- **mod + Shift + q** — kill window
- **mod + z** — rofi (drun)
- **mod + d** — rofi (run)
- **F1** — toggle mute
- **F2** — volume -5%
- **F3** — volume +5%
- **F5** — brightness -5%
- **F6** — brightness +5%
- **mod + shift + c** - reload config file
- **mod + w** - maximize window to edges
- **mod + ,** - focus-workspace-previous
- **mod + .** - focus-workspace-down
- **mod + {1,2,3,4,5,6,7}** - switching to n-th wokrspace
- **alt + {H,L,J,K}** - focus {left,right,down,up}
- **mod + shift + {H,L,J,K}** - focus {left,right,down,up}
- **print** - flameshot gui -p "$HOME/Pictures/ScreenShot/"

## Services

Session daemons run as systemd user units attached to `niri.service`:

- `waybar-niri.service` — Waybar using `~/.config/niri/waybar`
- `swayidle-niri.service` — idle management and screen lock before sleep
- `clipman-niri.service` — clipboard manager
- `fcitx5-niri.service` — input method
- `kanshi-niri.service` — output configuration

These units are started only when Niri is launched through `niri-session`
(the display-manager entry or `niri-session -l`). Starting `niri` directly
does not start them.

`waypaper --restore` remains a startup action in `config.kdl`; it selects the
wallpaper and replaces `swaybg`, so it is not supervised as a service.

## Appearance

- background transparent
    - opacity: 0.8
- background effect
    - xray: true
    - blur: false
