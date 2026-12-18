# AGENTS.md

This repository manages Home Manager configurations for U1traVeno's machines
(`veno@headless`, `veno@wsl`, and `veno@macbook`). Treat it as configuration
that affects real user home directories, not as a disposable package list.

## Repository structure

- `flake.nix` is the single source of truth for `<user>@<host>` outputs,
  deriving `homeConfigurations` and `checks` from one table and injecting
  `homeConfiguration` into modules (used by `pi-sync`).
- `hosts/headless-veno.nix` composes `/home/veno` on headless x86_64 Linux
  hosts (the Fedora ThinkPad and the RHEL 9 VM); "headless" names a role, not
  a machine.
- `hosts/wsl-veno.nix` composes `/home/veno` on WSL2 Fedora 45 (`x86_64-linux`).
- `hosts/macbook-veno.nix` composes `/Users/veno` on the Apple Silicon MacBook
  (`aarch64-darwin`).
- `modules/` contains shared packages, platform, programs, services, and shell
  modules.
- `packages/` contains packages maintained by this repository and external
  flake inputs.

Keep host-specific composition in `hosts/`. Add or change a shared module only
when the behavior should apply to every host that imports it.

## General operating rules

1. Inspect `git status`, the relevant host, and every imported module before
   editing. The worktree may contain intentional uncommitted changes.
2. Preserve unrelated changes. Never reset, restore, clean, or delete user work
   unless explicitly asked.
3. Prefer the smallest existing module that matches the dependency. Do not add
   a new abstraction for one package without a concrete reuse case.
4. Never put credentials, access tokens, SSH private keys, machine-local secrets,
   or generated authentication state in this repository.
5. Do not add packages merely because they may be useful later. Host imports are
   capability grants and should remain reviewable.
6. Do not run `sudo`, alter host system configuration, or change another user's
   file ownership as part of a Home Manager change.
7. Before applying a configuration, show and validate the proposed diff.

## Package ownership policy

Use Nix/Home Manager for stable runtimes and general command-line tools. Use the
upstream package manager when it is the primary distribution channel and the
tool updates frequently.

In particular, `modules/packages/node.nix` provides Node.js and a user-owned npm
prefix at `$HOME/.local/share/npm`. Install and update `lark-cli` and Codex with
npm under the target user's account; do not reintroduce repository-maintained
Nix derivations for them unless the maintainer explicitly changes this policy.
Do not run npm installation as root.

## Authoring and activation boundaries

The agent acts as a configuration author and reviewer, not the target user's
runtime identity.

- Confirm the target `<user>@<host>` before editing.
- Read only the repository files needed for the requested change. Do not inspect
  the user's unrelated home files, browser data, SSH directory, credential
  stores, or application state.
- Edit the target host or shared modules only within the user's stated scope.
- Build or evaluate the target configuration when permissions allow, but do not
  activate it as a different user, and never use `sudo -u`, `su`, copied
  credentials, SSH agent forwarding, or changed ownership to impersonate another
  user.
- Provide the exact `home-manager switch --flake '.#<user>@<host>'` command for
  the target user to run. Execute it only when the user explicitly requests
  activation and the process is already running as that user.
- Treat changes to shared modules as affecting every importing host. Validate
  all affected configurations or clearly state which ones were not validated.

## Validation

For a narrow host change, at minimum evaluate or build the affected Home Manager
configuration. For shared module or flake changes, validate every affected host.
If a new file is untracked, a Git-backed flake reference omits it; use an
explicit path flake URL for pre-commit validation:

```bash
nix --extra-experimental-features 'nix-command flakes' \
  eval "path:$PWD#homeConfigurations.\"<user>@<host>\".activationPackage.drvPath" \
  --raw
```

Do not claim success when evaluation was skipped because the Nix daemon, network,
or required credentials were unavailable; report the limitation explicitly.

Do not commit, push, open a pull request, or activate a configuration unless the
user requested that external or runtime action.
