# AGENTS.md

Guidance for AI agents working in this repository.

## Repository map

- `hosts/`: per-machine configurations.
  - NixOS (`nixosConfigurations`): `nixosSwayDesktop`, `nixosSwayLaptop`
  - Home Manager (`homeConfigurations`): `archSway`, `archXfce`
- `modules/`: Home Manager modules shared by multiple hosts.
- `nixos/`: NixOS-only modules.

## Commits

- Write commit messages (subject and body) in English.
- Use `type(scope): summary` (scope is optional).
  - Common types: `feat`, `fix`, `update`, `chore`, `docs`, `refactor`.
  - Lowercase imperative summary, no trailing period.
- Keep one logical change per commit; split unrelated fixes.
- Explain the reason in the body when it is not obvious.
- Temporary workarounds must state why they exist and when they can be removed.
- Do not commit build artifacts such as `result` symlinks or logs.

Examples:

```text
feat(deepseek-harness): install dsh on NixOS hosts
fix(gpg): disable gcr-ssh-agent
docs: add AGENTS.md for commit and build conventions
```

## Build verification

Before reporting Nix changes as complete, build the host configuration you are
changing. For changes to `flake.nix`, `flake.lock`, or shared inputs, building
one representative host that exercises the change is enough; building every
affected host is not required. Evaluation alone is not verification: package
builds can still fail.

NixOS hosts:

```bash
nix build --impure --no-link '.#nixosConfigurations.<host>.config.system.build.toplevel'
```

Home Manager hosts:

```bash
nix build --impure --no-link '.#homeConfigurations.<host>.activationPackage'
```

Built-in builds are unprivileged; use `--no-link` so no `result` symlink is
left in the repository. Switching the live system (`sudo nixos-rebuild switch`
or `home-manager switch`) is a separate, user-run step. Do not run those
commands unless the user explicitly asks.

Docs-only changes do not need a Nix build. If a build fails, fix it and rerun;
if you cannot, report the exact command and error instead of claiming success.

## Nixpkgs workarounds

Prefer the narrowest fix for a broken package: a call-site override or a
corrected version/source, rather than a global overlay or a globally disabled
check. Add a comment explaining the cause and the condition for removing the
workaround.
