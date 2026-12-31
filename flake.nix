{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    flake-parts.follows = "baskingspot/flake-parts";
    baskingspot = {
      url = "github:baskingspot/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      # imports and inputsFrom below mirror each other. The toolchain is picked
      # once, from build.zig.zon: the floor names the release line, and the
      # newest patch in it is the compiler. A template is copied before `zig
      # init` writes the manifest, so `fallback` is the line to start from.
      imports = with inputs.baskingspot.flakeModules; [
        base
        shed
        docs
        shell
        (zig.fromBuildZon {
          file = ./build.zig.zon;
          fallback = "0.17";
        })
      ];

      perSystem =
        {
          pkgs,
          config,
          system,
          ...
        }:
        {
          devShells.default = pkgs.mkShell {
            inputsFrom = [
              config.devShells.base
              config.devShells.shed
              config.devShells.docs
              config.devShells.shell
              config.devShells.zig
            ];

            # Project-specific tools.
            packages = with pkgs; [
              # The edit loop's compiler (`just test`).
              (import ./nix/bs.nix { inherit pkgs system; })
              # The encoding_rs oracle (`just oracle`) and the Rust benchmark
              # arm; Cargo.lock pins the crates.
              cargo
              rustc
              rustfmt
              # The Go benchmark arm (golang.org/x/text, pinned by go.sum),
              # and benchstat from golang.org/x/perf.
              go
              goperf
              # The C benchmark arms: ICU, found with pkg-config, glibc's
              # iconv, and GNU libiconv.
              icu
              libiconvReal
              pkg-config
              # The web-platform-tests harness runs the package as
              # WebAssembly under Node.
              nodejs
              # `zig build test -fqemu` on a big-endian target (`just
              # test-big-endian`).
              qemu-user
              # The benchmarks: taskset pins every arm to one core, GNU time
              # gives each arm's peak RSS, curl fetches the corpus.
              util-linux
              time
              curl
              # The detection scoring harness's uchardet arm
              # (test/detect/uchardet.c); chardetng comes through Cargo.
              libuchardet
            ];
          };
        };
    };
}
