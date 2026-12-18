# dotfiles

Home Manager configuration for U1traVeno's development environments:

- `veno@headless` — shared home for headless `x86_64-linux` hosts (the Fedora
  ThinkPad and the RHEL 9 VM)
- `veno@wsl` — home for WSL2 Fedora 45 (`x86_64-linux`)
- `veno@macbook` — home for the Apple Silicon MacBook (`aarch64-darwin`)

```bash
home-manager switch --flake '.#<user>@<host>'
```

## Bootstrap a fresh WSL2 Fedora 45

On a fresh Fedora 45 WSL2 instance (default user `veno`, systemd enabled in
`/etc/wsl.conf`):

1. Install minimal prerequisites if not already present:

   ```bash
   sudo dnf install -y curl git tar xz
   ```

2. Install Nix in multi-user mode (WSL2's kernel runs without SELinux, so the
   standard `--daemon` installer works directly), then open a new shell:

   ```bash
   bash <(curl -L https://nixos.org/nix/install) --daemon
   ```

3. Enable flakes for your user:

   ```bash
   mkdir -p ~/.config/nix
   echo 'experimental-features = nix-command flakes' >> ~/.config/nix/nix.conf
   ```

4. Clone to `~/dotfiles`:

   ```bash
   git clone https://github.com/U1traVeno/dotfiles.git ~/dotfiles
   ```

5. First activation (`-b bak` renames Fedora's default `~/.bashrc` and
   `~/.bash_profile` instead of aborting):

   ```bash
   nix run github:nix-community/home-manager -- switch --flake ~/dotfiles#veno@wsl -b bak
   ```

Afterwards, interactive bash hands over to the Nix-installed zsh without `chsh`
(escape hatch: `NO_EXEC_ZSH=1 bash -l`). Local tmux uses `Ctrl-Space` so
`Ctrl-b` reaches nested SSH sessions to `veno@headless`, and `xclip` bridges
UTF-8 text and PNG images to the Windows clipboard via WSL interop.

## Bootstrap a fresh Linux

A new headless machine (tested target: RHEL 9, x86_64) needs these steps, in
this order. Only the first needs root, and none of it is done by Home Manager
itself because Nix has to exist first.

1. Install Nix in multi-user mode. `/nix` is shared by every user, so this is
   the one step that needs root; on a machine where you have no sudo, ask an
   administrator to run it (it creates `/nix`, the `nixbld` users and
   `nix-daemon.service`, and edits `/etc/nix` and `/etc/profile.d`):

   ```bash
   bash <(curl -L https://nixos.org/nix/install) --daemon
   ```

2. Enable flakes for your user, then open a new shell:

   ```bash
   mkdir -p ~/.config/nix
   echo 'experimental-features = nix-command flakes' >> ~/.config/nix/nix.conf
   ```

3. Clone to `~/dotfiles` (`pi-sync` and the Pi module assume this path; the
   repository is public, so HTTPS needs no credentials):

   ```bash
   git clone https://github.com/U1traVeno/dotfiles.git ~/dotfiles
   ```

4. First activation. `-b bak` renames an existing `~/.bashrc` and friends
   instead of aborting. Keep your current SSH session open until a second one
   logs in correctly:

   ```bash
   nix run github:nix-community/home-manager -- switch --flake ~/dotfiles#veno@headless -b bak
   ```

Afterwards, interactive bash sessions hand over to the Nix-installed zsh
without `chsh` (see `modules/shell/bash.nix`). If zsh ever breaks, get a plain
shell with `ssh -t host 'NO_EXEC_ZSH=1 bash -l'`.

`loginctl enable-linger` is only needed for systemd user services that must
run while logged out (`frpc`); skip it otherwise.

## Pi Agent

Pi's shared settings and provider endpoints live under `pi/`. Home Manager links
those manifests into `~/.pi/agent/` without routing them through a read-only Nix
store file, so Pi can continue to manage its package list.

Run the following on either Veno host to pull dotfiles, apply its Home Manager
configuration, and update all unpinned Pi packages:

```bash
pi-sync
```

Credentials, sessions, project trust, and installed npm/git package data remain
machine-local under `~/.pi/agent/` and must not be committed.
