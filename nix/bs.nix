# The pinned bs release, our Zig compiler, which builds and runs the tests in
# Debug in a fraction of the time zig takes (`just test`).
{ pkgs, system }:
let
  version = "0.2.1";
  host =
    {
      x86_64-linux = {
        name = "linux-x64";
        sha256 = "sha256-ZqnjXSVTLmjc9TQrlcnpMTQMfRVGuAWr5zFAasiAM6w=";
      };
      aarch64-linux = {
        name = "linux-arm64";
        sha256 = "sha256-pdYesJz3QJlsyl/Bk5z9coqnLnb6nK9JbZJIvr+JpRY=";
      };
      aarch64-darwin = {
        name = "macos-arm64";
        sha256 = "sha256-6QWm9hZ5BAZPZHYJiedq1YreIxi+xGWRFelGGPeZ2TM=";
      };
    }
    .${system};
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "bs-release";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/baskingspot/bs/releases/download/v${version}/bs-v${version}-${host.name}.tar.gz";
    inherit (host) sha256;
  };
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    install -D bs $out/bin/bs
    runHook postInstall
  '';
}
