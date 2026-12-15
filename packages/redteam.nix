# Red-team tools that nixpkgs does not carry.
#
# One file, a handful of small derivations, because none of them needs a patch
# set of its own. Split a tool into its own directory only when it starts
# carrying patches or extra inputs.
{ lib
, stdenv
, buildGoModule
, fetchFromGitHub
, fetchurl
, jre_headless
, libpcap
, makeWrapper
, pkg-config
, python3
}:

{
  # Intranet asset scanner (the fscan successor many teams moved to). The Go
  # module sits in v2/; the repository root only holds tooling, and the
  # template submodule it points at is already embedded upstream as generated
  # Go source, so no submodule fetch is needed.
  gogo = buildGoModule rec {
    pname = "gogo";
    version = "2.15.0";

    src = fetchFromGitHub {
      owner = "chainreactors";
      repo = "gogo";
      tag = "v${version}";
      hash = "sha256-pJFzV5a/NRryyObz9Z4SH6YQLXC2AhqNtKZzFWhg0Tk=";
    };

    modRoot = "v2";

    # `go mod vendor` would also have to resolve v2/cmd/tinygo, which imports
    # packages the module does not require; the module cache path skips that.
    proxyVendor = true;

    vendorHash = "sha256-yyEb1S7gtdsD30sdx65qsC3BlU+pcfog6UMtxzMRcTM=";

    ldflags = [
      "-s"
      "-w"
      "-X"
      "github.com/chainreactors/gogo/v2/core.ver=v${version}"
    ];

    doCheck = false;

    meta = {
      description = "Automated intranet scanning engine for red teams";
      homepage = "https://github.com/chainreactors/gogo";
      license = lib.licenses.gpl3Only;
      mainProgram = "gogo";
      platforms = lib.platforms.unix;
    };
  };

  # HTTP tunnel client: point it at a suo5 JSP already dropped on a Tomcat and
  # it exposes a SOCKS5 proxy whose traffic looks like ordinary HTTP. The
  # server half is a JSP/内存马 deployed by hand, not something Nix installs.
  suo5 = buildGoModule rec {
    pname = "suo5";
    version = "2.1.0";

    src = fetchFromGitHub {
      owner = "zema1";
      repo = "suo5";
      tag = "v${version}";
      hash = "sha256-vt59rY0DfrpxyUu23hLqTovEa10rvAr4zJV4gKu5eAU=";
    };

    # Only the CLI: the module also holds test and CI helper commands under
    # gui/ and .github/actions that are not part of the released binary.
    subPackages = [ "." ];

    # Upstream's go.mod is not tidy: `go mod vendor` refuses it and a plain
    # download misses indirect requirements. Tidy inside the module-cache
    # derivation, which is the only phase that has network.
    proxyVendor = true;

    modPostBuild = "go mod tidy";

    vendorHash = "sha256-sbA84W9jZfI+AuV1zt4b9arHraH7R1WjtyJxukJ6skg=";

    # ... and let the build finish the same go.mod update from that cache
    # instead of failing in -mod=readonly.
    preBuild = ''
      export GOFLAGS="$GOFLAGS -mod=mod"
    '';

    ldflags = [ "-s" "-w" "-X" "main.Version=v${version}" ];

    doCheck = false;

    meta = {
      description = "High-performance HTTP tunnel (SOCKS5 over ordinary HTTP)";
      homepage = "https://github.com/zema1/suo5";
      license = lib.licenses.mit;
      mainProgram = "suo5";
      platforms = lib.platforms.unix;
    };
  };

  # Stateless subdomain brute forcer: raw IP packets instead of TCP connects,
  # so it resolves at packet rates. Upstream has no release since v0.7, so this
  # tracks the last master commit.
  ksubdomain = buildGoModule rec {
    pname = "ksubdomain";
    version = "unstable-2022-02-07";

    src = fetchFromGitHub {
      owner = "knownsec";
      repo = "ksubdomain";
      rev = "ef8fa609add72af6765a1e6342811dd164f438f7";
      hash = "sha256-wZGKImweCTkxkWvwccb2pKQOm0bbi2FEmv8/QmX/RPo=";
    };

    subPackages = [ "cmd" ];

    # `go build ./cmd` names the binary after the directory.
    postInstall = ''
      mv $out/bin/cmd $out/bin/ksubdomain
    '';

    vendorHash = "sha256-y5uhZGzJxuy/V2B5r/6PYAGYURoezN52RrU21YzgWj4=";

    # Captures and injects raw packets through libpcap (cgo).
    buildInputs = [ libpcap ];
    nativeBuildInputs = [ pkg-config ];

    ldflags = [ "-s" "-w" ];

    doCheck = false;

    meta = {
      description = "Stateless subdomain brute forcer";
      homepage = "https://github.com/knownsec/ksubdomain";
      license = lib.licenses.mit;
      mainProgram = "ksubdomain";
      platforms = lib.platforms.unix;
    };
  };

  # C2 framework. Packaged from the official release binaries because the
  # server build embeds implant assets that upstream downloads at build time
  # (`go run ./util/cmd/assets`), which a sandboxed build cannot do. Adding a
  # platform is one line in `names` plus two hashes.
  sliver =
    let
      # Upstream ships one raw binary per platform; the key is the nix system.
      names = {
        "aarch64-darwin" = { server = "darwin-arm64"; client = "macos-arm64"; };
      }.${stdenv.hostPlatform.system};
    in
    stdenv.mkDerivation rec {
      pname = "sliver";
      version = "1.7.9";

      server = fetchurl {
        url = "https://github.com/BishopFox/sliver/releases/download/v${version}/sliver-server_${names.server}";
        hash = "sha256-+MAHox79pdcICJkQwxVdDhcvQ0Ekry6pg6m5f0h/HU8=";
      };

      client = fetchurl {
        url = "https://github.com/BishopFox/sliver/releases/download/v${version}/sliver-client_${names.client}";
        hash = "sha256-/Z/a6wSOZM93TBPjGGEQP2Gt2YXCaTBl3wtU95rdlgY=";
      };

      dontUnpack = true;

      installPhase = ''
        runHook preInstall
        install -Dm755 $server $out/bin/sliver-server
        install -Dm755 $client $out/bin/sliver-client
        runHook postInstall
      '';

      meta = {
        description = "Adversary simulation and red teaming platform";
        homepage = "https://github.com/BishopFox/sliver";
        license = lib.licenses.gpl3Only;
        mainProgram = "sliver-client";
        platforms = [ "aarch64-darwin" ];
      };
    };

  # Java deserialization payload generator. Packaged as the released all-in-one
  # jar ("all" = every gadget chain plus the dependencies they need) behind a
  # launcher, because that is the artifact upstream supports.
  ysoserial = stdenv.mkDerivation rec {
    pname = "ysoserial";
    version = "0.0.6";

    src = fetchurl {
      url = "https://github.com/frohoff/ysoserial/releases/download/v${version}/ysoserial-all.jar";
      hash = "sha256-LJvd1qGk7GbBB46pfay2HrZtHEGux7bSHjxyIUzhcPE=";
    };

    nativeBuildInputs = [ makeWrapper ];
    dontUnpack = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/share/ysoserial
      cp $src $out/share/ysoserial/ysoserial-all.jar
      makeWrapper ${jre_headless}/bin/java $out/bin/ysoserial \
        --add-flags "-jar $out/share/ysoserial/ysoserial-all.jar"
      runHook postInstall
    '';

    meta = {
      description = "Unsafe deserialization payload generator for Java";
      homepage = "https://github.com/frohoff/ysoserial";
      license = lib.licenses.mit;
      mainProgram = "ysoserial";
      platforms = lib.platforms.unix;
    };
  };

  # JWT attack toolkit: a single script plus its wordlists, run against one
  # Python environment that already has the five dependencies.
  jwt-tool =
    let
      # requirements.txt also lists `cprint`, but that name is stale: the
      # script only imports cprint from termcolor.
      pythonEnv = python3.withPackages (ps: with ps; [
        pycryptodomex
        ratelimit
        requests
        termcolor
      ]);
    in
    stdenv.mkDerivation rec {
      pname = "jwt-tool";
      version = "2.3.0";

      src = fetchFromGitHub {
        owner = "ticarpi";
        repo = "jwt_tool";
        tag = "v${version}";
        hash = "sha256-hro7Big55b26BW3hyr8pE7f8vq/ley+M4Yiuk9SJObg=";
      };

      nativeBuildInputs = [ makeWrapper ];

      installPhase = ''
        runHook preInstall
        mkdir -p $out/share/jwt-tool
        cp jwt_tool.py *.txt $out/share/jwt-tool/
        makeWrapper ${pythonEnv}/bin/python3 $out/bin/jwt-tool \
          --add-flags $out/share/jwt-tool/jwt_tool.py
        runHook postInstall
      '';

      meta = {
        description = "JWT testing and exploitation toolkit";
        homepage = "https://github.com/ticarpi/jwt_tool";
        license = lib.licenses.gpl3Only;
        mainProgram = "jwt-tool";
        platforms = lib.platforms.unix;
      };
    };

  # PE -> position independent shellcode generator. The bundled lib/aplib64.a
  # is an ELF archive (its members include elfstubs.o), so this links only on
  # Linux; on darwin the linker rejects the archive. Cross-building for Windows
  # produces donut.exe, which is of no use on a POSIX attack host.
  donut = stdenv.mkDerivation rec {
    pname = "donut";
    version = "1.1";

    src = fetchFromGitHub {
      owner = "TheWover";
      repo = "donut";
      tag = "v${version}";
      hash = "sha256-gKa7ngq2+r4EYRdwH9AWnJodJjCdppzKch4Ve/4ZPhk=";
    };

    # Upstream's own POSIX recipe, from the `donut:` target in Makefile.
    buildPhase = ''
      runHook preBuild
      $CC -Wunused-function -Wall -fpack-struct=8 -DDONUT_EXE -I include \
        donut.c hash.c encrypt.c format.c loader/clib.c lib/aplib64.a -odonut
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm755 donut $out/bin/donut
      runHook postInstall
    '';

    meta = {
      description = "Generates position-independent shellcode from .NET assemblies and PE files";
      homepage = "https://github.com/TheWover/donut";
      license = lib.licenses.bsd3;
      mainProgram = "donut";
      platforms = lib.platforms.linux;
    };
  };
}
