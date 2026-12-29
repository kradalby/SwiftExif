{
  inputs = {
    nixpkgs.url = "nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    self,
    nixpkgs,
    flake-utils,
    ...
  }:
  # Not eachDefaultSystem: nixpkgs 26.11 dropped x86_64-darwin and throws on eval.
    flake-utils.lib.eachSystem ["x86_64-linux" "aarch64-linux" "aarch64-darwin"]
    (system: let
      pkgs = import nixpkgs {inherit system;};
    in {
      # A library, so what there is to build is its tests.
      checks.test = pkgs.swiftPackages.stdenv.mkDerivation {
        name = "SwiftExif-test";
        src = pkgs.lib.fileset.toSource {
          root = ./.;
          fileset = pkgs.lib.fileset.unions [./Package.swift ./Sources ./Tests];
        };
        nativeBuildInputs = with pkgs; [swift swiftpm pkg-config];
        buildInputs = with pkgs; [libexif libiptcdata];
        # Not swift-build, the default since 6.4: it is unreliable in nixpkgs.
        swiftpmFlags = ["--build-system" "native"];
        doCheck = true;
        # A test bundle can exit 0 having run nothing.
        preCheck = ''
          swiftpmFlagsArray+=(--xunit-output "$TMPDIR/results.xml")
        '';
        postCheck = ''
          grep -qs '<testcase classname="SwiftExifTests\.' "$TMPDIR"/results*.xml
        '';
        installPhase = "touch $out";
      };

      # `nix develop`
      devShells.default = pkgs.mkShell {
        nativeBuildInputs = [pkgs.pkg-config];
        buildInputs = with pkgs;
          [
            clang
            coreutils
            libexif
            libiptcdata
            swift-format
            sourcekit-lsp
          ]
          ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            swift
            swift-corelibs-libdispatch
          ];
      };
    });
}
