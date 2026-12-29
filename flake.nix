{
  description = "SwiftExif - EXIF and IPTC reads for Swift";

  # Pins live in .tack/pins.toml (`recomposable = true`); flake.nix only declares
  # placeholders so plain flakes can `follows` them (manic-systems/tack#260).
  inputs = {
    empty = {
      url = "file+https://raw.githubusercontent.com/NixOS/nixpkgs/619c39f6eac5d1ed6b8f073a9414baf7034b2356/nixos/tests/empty-file";
      flake = false;
    };
    nixpkgs.follows = "empty";
  };

  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) {
        overrides = args.tackOverrides or { };
        flakeInputs = args;
      };
      inherit (inputs) nixpkgs;
      inherit (nixpkgs) lib;

      eachSystem =
        f:
        lib.genAttrs [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (
          system: f nixpkgs.legacyPackages.${system}
        );

      only =
        paths:
        lib.fileset.toSource {
          root = ./.;
          fileset = lib.fileset.unions paths;
        };

      swiftExifFor =
        pkgs:
        pkgs.swiftPackages.stdenv.mkDerivation (finalAttrs: {
          pname = "SwiftExif";
          version = "0.1.0";
          # Tests are for passthru.tests.unit, but SwiftPM rejects a manifest
          # whose test target has no sources.
          src = only [
            ./Package.swift
            ./Sources
            ./Tests/SwiftExifTests
          ];

          nativeBuildInputs = with pkgs; [
            swift
            swiftpm
            pkg-config
          ];
          # Propagated: the module and the archive both refer to them.
          propagatedBuildInputs = with pkgs; [
            libexif
            libiptcdata
          ];

          # Not swift-build, the default since 6.4: it is unreliable in nixpkgs.
          swiftpmFlags = [
            "--build-system"
            "native"
          ];

          # swiftpmHook installs shared libraries only. Importing SwiftExif loads
          # the C modules it imports, so they ship too.
          postInstall =
            let
              os = if pkgs.stdenv.hostPlatform.isDarwin then "macosx" else "linux";
            in
            ''
              products=$(swiftpmBinPath)
              install -Dm644 -t $out/lib "$products/libSwiftExif.a"
              install -Dm644 -t $out/lib/swift/${os} "$products"/Modules/SwiftExif.swift{module,doc}

              mkdir -p $out/include
              cp -r Sources/exif Sources/iptc $out/include/
              cp -r Sources/ExifFormat/include $out/include/ExifFormat
              echo 'module ExifFormat { header "exif_format.h" export * }' > $out/include/ExifFormat/module.modulemap
            '';

          passthru.tests = {
            unit = finalAttrs.finalPackage.overrideAttrs {
              pname = "SwiftExif-unit-tests";
              src = only [
                ./Package.swift
                ./Sources
                ./Tests
              ];
              doCheck = true;
              # A test bundle can exit 0 having run nothing.
              preCheck = ''
                swiftpmFlagsArray+=(--xunit-output "$TMPDIR/results.xml")
              '';
              postCheck = ''
                grep -qs '<testcase classname="SwiftExifTests\.' "$TMPDIR"/results*.xml
              '';
              # A directory: fixupPhase records the propagated inputs in it.
              installPhase = "mkdir $out";
            };

            # What the package installs is enough to import, link and run.
            consumer = pkgs.swiftPackages.stdenv.mkDerivation {
              name = "SwiftExif-consumer";
              src = ./nix/consumer;
              inherit (finalAttrs) nativeBuildInputs swiftpmFlags;
              buildInputs = [ finalAttrs.finalPackage ];
              installPhase = ''
                "$(swiftpmBinPath)/consumer" ${./Tests/test.jpg}
                touch $out
              '';
            };
          };

          meta = {
            description = "EXIF and IPTC reads for Swift";
            homepage = "https://github.com/kradalby/SwiftExif";
            license = lib.licenses.eupl12;
          };
        });
    in
    {
      packages = eachSystem (pkgs: rec {
        SwiftExif = swiftExifFor pkgs;
        default = SwiftExif;
      });

      checks = eachSystem (pkgs: {
        inherit (self.packages.${pkgs.stdenv.hostPlatform.system}.default.tests) unit consumer;
      });

      # `nix develop`
      devShells = eachSystem (pkgs: {
        default = pkgs.mkShell {
          nativeBuildInputs = [ pkgs.pkg-config ];
          buildInputs =
            with pkgs;
            [
              clang
              coreutils
              libexif
              libiptcdata
              swift-format
              sourcekit-lsp
            ]
            ++ lib.optionals stdenv.hostPlatform.isLinux [
              swift
              swift-corelibs-libdispatch
            ];
        };
      });
    };
}
