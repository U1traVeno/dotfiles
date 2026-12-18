{ config, lib, pkgs, ... }:
# Home configuration for a fresh WSL2 Fedora 45 installation (x86_64-linux).
#
# WSL2 is driven directly from a Windows terminal emulator rather than as a
# remote SSH box, so this host pairs with headless-veno.nix the same way
# macbook-veno.nix does: local tmux takes Ctrl-Space (leaving Ctrl-b for nested
# remote tmux sessions), frp is omitted, and clipboard access goes directly to
# the Windows host via WSL interop instead of the MacBook SSH clipbridge.
let
  # Claude Code pastes images on Linux by shelling out to
  # `xclip -selection clipboard -t TARGETS|image/png -o`, and terminal tools
  # such as Neovim also call `xclip -selection clipboard [-i|-o]` for text.
  # Bridging directly to Windows PowerShell works even inside detached tmux
  # sessions or without WSLg GUI apps running, and handles UTF-8 text and PNG
  # screenshots without Windows OEM codepage mangling.
  xclip-wsl = pkgs.writeShellApplication {
    name = "xclip";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      selection=clipboard
      target=""
      mode=in

      while [ $# -gt 0 ]; do
        case "$1" in
          -selection|-sel)
            if [ $# -lt 2 ]; then
              echo "xclip: missing argument for $1" >&2
              exit 2
            fi
            selection=$2
            shift
            ;;
          -t|-target)
            if [ $# -lt 2 ]; then
              echo "xclip: missing argument for $1" >&2
              exit 2
            fi
            target=$2
            shift
            ;;
          -o|-out) mode=out ;;
          -i|-in) mode=in ;;
          -l|-loops)
            if [ $# -ge 2 ]; then
              shift
            fi
            ;;
          -quiet|-silent|-verbose) ;;
          *) ;;
        esac
        shift
      done

      if [ "$selection" != clipboard ]; then
        echo "xclip: only '-selection clipboard' is bridged to Windows" >&2
        exit 1
      fi

      ps="$(command -v powershell.exe 2>/dev/null || true)"
      if [ -z "$ps" ] && [ -x /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe ]; then
        ps=/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe
      fi
      if [ -z "$ps" ]; then
        echo "xclip: powershell.exe not found (is WSL interop enabled?)" >&2
        exit 1
      fi

      run_ps() {
        "$ps" -NoProfile -NonInteractive -STA -Command "$1"
      }

      if [ "$mode" = in ]; then
        # PowerShell variables are intentionally not expanded by bash.
        # shellcheck disable=SC2016
        run_ps '
          [Console]::InputEncoding = [System.Text.Encoding]::UTF8
          Add-Type -AssemblyName System.Windows.Forms
          $text = [Console]::In.ReadToEnd()
          if ($text.Length -gt 0) {
            [System.Windows.Forms.Clipboard]::SetText($text)
          } else {
            [System.Windows.Forms.Clipboard]::Clear()
          }
        '
        exit 0
      fi

      case "$target" in
        TARGETS)
          run_ps '
            Add-Type -AssemblyName System.Windows.Forms
            if ([System.Windows.Forms.Clipboard]::ContainsImage()) {
              Write-Output "image/png"
            }
            if ([System.Windows.Forms.Clipboard]::ContainsText()) {
              Write-Output "UTF8_STRING"
              Write-Output "text/plain"
            }
          ' | tr -d '\r'
          ;;
        image/png)
          # PowerShell variables are intentionally not expanded by bash.
          # shellcheck disable=SC2016
          run_ps '
            Add-Type -AssemblyName System.Windows.Forms
            Add-Type -AssemblyName System.Drawing
            $img = [System.Windows.Forms.Clipboard]::GetImage()
            if ($null -eq $img) { exit 1 }
            $ms = New-Object System.IO.MemoryStream
            $img.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
            [Convert]::ToBase64String($ms.ToArray())
          ' | tr -d '\r\n' | base64 -d
          ;;
        ""|text/plain|UTF8_STRING|STRING)
          # PowerShell variables and backtick escapes are intentionally not expanded by bash.
          # shellcheck disable=SC2016
          run_ps '
            [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
            Add-Type -AssemblyName System.Windows.Forms
            if (-not [System.Windows.Forms.Clipboard]::ContainsText()) { exit 1 }
            $text = [System.Windows.Forms.Clipboard]::GetText()
            [Console]::Write(($text -replace "`r`n", "`n"))
          '
          ;;
        *)
          exit 1
          ;;
      esac
    '';
  };

  # User-level OpenSSH daemon managed purely through Nix/Home Manager (no dnf
  # openssh-server required). Listens on loopback port 2222 so it never collides
  # with Windows' own sshd on port 22 and can be reached from remote clients via
  # ProxyJump through the Windows host using WSL2 localhostForwarding.
  sshdConfig = pkgs.writeText "wsl-sshd-config" ''
    Port 2222
    ListenAddress 127.0.0.1
    HostKey ${config.home.homeDirectory}/.config/sshd/ssh_host_ed25519_key
    AuthorizedKeysFile ${config.home.homeDirectory}/.ssh/authorized_keys
    PidFile none
    UsePAM no
    UseDNS no
    PubkeyAuthentication yes
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    AllowTcpForwarding yes
    PrintMotd no
    AcceptEnv LANG LC_*
    Subsystem sftp ${pkgs.openssh}/libexec/sftp-server
  '';

  sshdHostKeygen = pkgs.writeShellApplication {
    name = "wsl-sshd-keygen";
    runtimeInputs = [ pkgs.coreutils pkgs.openssh ];
    text = ''
      dir="$HOME/.config/sshd"
      key="$dir/ssh_host_ed25519_key"
      mkdir -p "$dir"
      chmod 700 "$dir"
      if [ ! -f "$key" ]; then
        ssh-keygen -t ed25519 -N "" -f "$key"
      fi
    '';
  };
in
{
  imports = [
    ../modules/platform/system-ca.nix
    ../modules/programs/pi-agent.nix
    ../modules/shell/bash.nix
    ../modules/shell/zsh.nix
    ../modules/shell/tmux.nix
    ../modules/shell/direnv.nix
    ../modules/packages/base.nix
    ../modules/packages/node.nix
    ../modules/packages/modern-unix.nix
    ../modules/packages/modern-tui.nix
    ../modules/packages/media.nix
    ../modules/packages/agents.nix
    ../modules/packages/python.nix
    ../modules/packages/golang.nix
    ../modules/packages/rust.nix
    ../modules/packages/compilers.nix
    ../modules/packages/cli.nix
  ];

  home = {
    username = "veno";
    homeDirectory = "/home/veno";
    stateVersion = "26.05";

    # `cargo install` puts binaries here rather than in the nix profile, so
    # this stays on PATH even though cargo itself comes from
    # modules/packages/rust.nix.
    sessionPath = [ "$HOME/.cargo/bin" ];

    packages = [ xclip-wsl ];

    sessionVariables = {
      EDITOR = "nvim";
      # Programs from nixpkgs link their own glibc, which may not match Fedora
      # 45's distribution locale-archive format and can warn about LC_* or
      # mangle UTF-8. Point them at nixpkgs' archive while leaving LANG to the
      # distribution / terminal.
      LOCALE_ARCHIVE = "${pkgs.glibcLocales}/lib/locale/locale-archive";
    };
  };

  # C-Space is this host's tmux prefix so that a bare Ctrl-b reaches the tmux
  # on the far side of an SSH session (see modules/shell/tmux.nix).
  programs.tmux.prefix = "C-Space";

  # yazi itself comes from modules/packages/modern-tui.nix.
  xdg.configFile."yazi/yazi.toml".source = ../config/yazi/yazi.toml;

  systemd.user.services.sshd = {
    Unit = {
      Description = "User OpenSSH daemon for WSL2 access";
      After = [ "network.target" ];
    };

    Service = {
      ExecStartPre = lib.getExe sshdHostKeygen;
      ExecStart = "${pkgs.openssh}/bin/sshd -D -e -f ${sshdConfig}";
      Restart = "on-failure";
      RestartSec = 5;
    };

    Install.WantedBy = [ "default.target" ];
  };

  programs.home-manager.enable = true;
}
