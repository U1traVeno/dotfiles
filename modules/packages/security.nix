{ lib, pkgs, ... }:
# Personal offensive-security toolkit: recon, web, intranet/AD, C2, pivoting,
# offline cracking. One module so a host opts into the whole set with a single
# import, and stays out of every host that does not need it.
#
# Everything comes in through Nix: nixpkgs for the bulk of it, packages/redteam.nix
# for what nixpkgs does not carry (gogo, suo5, ksubdomain, sliver, ysoserial,
# jwt-tool, donut). `home-manager switch` is therefore the only install step.
let
  # nixpkgs restricts ligolo-ng to Linux/Windows because that is what upstream
  # tests. It is pure Go and builds here, so lift the platform list locally
  # rather than forking the package.
  ligolo-ng = pkgs.ligolo-ng.overrideAttrs (old: {
    meta = old.meta // { platforms = lib.platforms.unix; };
  });
in
{
  home.packages = with pkgs; [
    # --- Recon: what exists, on what host, running what -------------------
    nmap        # port/service/version detection, NSE scripts
    masscan     # stateless SYN scan across wide ranges
    naabu       # the same job in Go, no raw-socket privileges needed
    subfinder   # passive subdomain enumeration from public sources
    dnsx        # resolve, validate and brute force those names
    ksubdomain  # stateless subdomain brute force, packet rate
    httpx       # liveness, status, title, tech stack, CDN
    katana      # crawler: builds the URL list that feeds ffuf and nuclei

    # --- Web --------------------------------------------------------------
    ffuf        # fuzzing: directories, vhosts, parameters, values
    feroxbuster # recursive content discovery with sane defaults
    sqlmap      # SQL injection detection and exploitation
    nuclei      # template-driven CVE/misconfiguration triage
    jwt-tool    # JWT attacks: none/weak key/jwks confusion/key injection
    ysoserial   # Java deserialization payloads for the gadget on the target

    # --- Intranet and Active Directory ------------------------------------
    fscan       # host/port/weak-credential sweep of a new segment
    gogo        # fscan successor: fingerprints, PoCs, built-in proxies
    certipy     # AD CS abuse: enumerate templates, request certificates
    kerbrute    # Kerberos username enumeration and password spraying
    evil-winrm  # WinRM shell with upload/download
    python3Packages.impacket # SMB/MSRPC/Kerberos toolkit (secretsdump.py, ...)

    # --- Command and control ----------------------------------------------
    sliver      # C2 server and client
    interactsh  # OOB client and server: confirms blind SSRF/RCE/XXE

    # --- Tunnelling and pivoting ------------------------------------------
    chisel      # TCP/UDP over HTTP; `R:socks` exposes a SOCKS5
    ligolo-ng   # TUN-based pivoting, one agent per network segment
    frp         # long-lived port mapping through a public VPS
    suo5        # SOCKS5 through a JSP already landed on a Java app server
    proxychains-ng # SOCKS wrapper for tools that cannot speak SOCKS themselves
    socat       # ad-hoc relays and single-port forwards

    # --- Offline cracking and wordlists -----------------------------------
    hashcat     # GPU/CPU hash cracking
    john        # jumbo build: many formats plus a rule engine
    seclists    # the standard wordlist collection
  ]
  # donut builds from source against an ELF-only archive bundled upstream, so
  # it exists on Linux only - see packages/redteam.nix for the details.
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.donut ];

  # chisel's `R:socks`, ligolo's proxy and suo5 all end up on a local SOCKS5
  # port; this is the config proxychains4 assumes when no -f is passed.
  home.file.".proxychains/proxychains.conf".text = ''
    strict_chain
    proxy_dns
    remote_dns_subnet 224
    tcp_read_time_out 15000
    tcp_connect_time_out 8000

    [ProxyList]
    socks5 127.0.0.1 1080
  '';
}
