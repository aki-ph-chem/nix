# How I handled the GTK2 dependency (PGOPHER)

## Background

nixpkgs `gtk2` (2.24.33, last released in December 2020) has been marked
`meta.problems.broken`, so evaluating it is now refused.

- Tracking issue: <https://github.com/NixOS/nixpkgs/issues/410814>
- Milestone: 26.11 ("migrate to gtk3/gtk4 by NixOS 27.05")
- It can still be built; only evaluation is rejected

In this repository, **PGOPHER is the only consumer** of gtk2.
`pgopher-x86_64-linux-gtk2.tgz` (a 2018 Free Pascal binary) links against
`libgtk-x11-2.0.so.0`, and I run it through nix-ld.

## What I did

**I pinned the nixpkgs revision from before gtk2 was removed as a dedicated
input and supplied it to PGOPHER only.**

1. I pinned a revision that still has gtk2 (`nixos-26.05`) as the
   `nixpkgs-gtk2` input.
   - Even if gtk2 disappears from the main nixpkgs, it remains in the pinned
     revision.
   - gtk2 has not been updated since 2020, so the pin never needs refreshing.
2. I removed `gtk2` from nix-ld, the global setting that applies to every
   downloaded binary.
3. I wrapped only the three PGOPHER binaries (`pgopher`, `pgo`, `tabslave`)
   with an `LD_LIBRARY_PATH` pointing at the pinned gtk2 and its dependencies
   (glib / pango / at-spi2-core / cairo / gdk-pixbuf / X11 libraries, etc.).
   - This matches the 2018 binary with the libraries from its own era.
   - Old glib/pango do not leak into other applications.
4. I did not use the `nixpkgs.config.problems.handlers."gtk+".broken`
   workaround (once gtk2 is actually deleted, it only yields
   `attribute 'gtk2' missing`, so it is useless).

### How nix-ld and LD_LIBRARY_PATH interact

When `LD_LIBRARY_PATH` is present in the environment, the nix-ld 2.x stub
prepends it to `NIX_LD_LIBRARY_PATH`:

```
LD_LIBRARY_PATH=$LD_LIBRARY_PATH:$NIX_LD_LIBRARY_PATH
```

(`src/main.rs`). In other words, **paths prepended by the wrapper take
priority**. The entry trampoline also stops this edit from propagating to
child processes. That lets the global nix-ld library set and the old gtk2 for
PGOPHER alone coexist safely.

## Changes

### `flake.nix`

```nix
nixpkgs-gtk2.url = "github:nixos/nixpkgs/nixos-26.05";
```

I deliberately omitted `follows` so it stays an independent revision. It is
locked to `github:nixos/nixpkgs/f1e5c35…` (2026-11-13) in `flake.lock`.

### `nixos/gui-app/default.nix`

I take the pkgs built from `nixpkgs-gtk2` and wrap PGOPHER:

```nix
pgopherGtk2 = pkgs.symlinkJoin {
  name = "pgopher-gtk2";
  paths = [ pgopher.packages.${pkgs.stdenv.hostPlatform.system}.default ];
  nativeBuildInputs = [ pkgs.makeWrapper ];
  postBuild = ''
    gtk2Libs="${
      pkgsGtk2.lib.makeLibraryPath (
        with pkgsGtk2;
        [
          gtk2 glib pango at-spi2-core cairo gdk-pixbuf
          libX11 libXext libXrender libXrandr libXcursor libXcomposite
          libXi libXinerama cups
        ]
      )
    }"
    for b in $out/bin/pgopher $out/bin/pgo $out/bin/tabslave; do
      wrapProgram "$b" --prefix LD_LIBRARY_PATH : "$gtk2Libs"
    done
  '';
};
```

Note: passing `gtk2.propagatedBuildInputs` straight to `makeLibraryPath`
picks the dev output (`-dev/lib`), so `.so.0` is not found at run time.
I therefore list the packages explicitly.

### Hosts (`nixosSwayDesktop` / `nixosSwayLaptop`)

I derive pkgs from the pinned input and pass them to the `gui-app` module:

```nix
pkgsGtk2 = nixpkgs-gtk2.legacyPackages.${system};  # or stdenv.hostPlatform.system
```

### `nixos/nix-ld/default.nix`

I removed `gtk2`. I kept `glib` / `gdk-pixbuf` / `pango` / `atk` / `cairo`
because other downloaded binaries can use them.

## Verification

Done on 2026-11-15:

1. Added `nixpkgs-gtk2` with `nix flake lock` and confirmed evaluation passes.
2. Confirmed with `nix eval .#nixosConfigurations.nixosSwayDesktop.config.users.users.aki.packages`
   and the `nixosSwayLaptop` equivalent that `pgopher-gtk2` is generated.
3. Launched PGOPHER with `LD_DEBUG=libs` and confirmed that
   `libgtk-x11-2.0.so.0` / `libglib-2.0.so.0` / `libpango-1.0.so.0` and
   friends all resolve from the pinned side (`nixos-26.05`).
4. Confirmed that `config.programs.nix-ld.libraries` does not contain `gtk2`.

Still to check:

- That the GUI actually renders on the machine (and the timezone patch is
  preserved).
- That gtk2 is gone from the system-wide closure after `nixos-rebuild switch`.

## Future

- The proper fix is to build PGOPHER myself against Lazarus's GTK3 widgetset.
  If upstream starts shipping a GTK3 binary, the pin becomes unnecessary.
- `nix flake update` (the weekly CI) will also move `nixpkgs-gtk2` along the
  26.05 branch. That brings security fixes; to freeze the closure completely,
  leave the revision in `flake.lock` as is.
- Even after the 26.05 branch reaches EOL, the revision remains available, so
  this keeps working as is.
