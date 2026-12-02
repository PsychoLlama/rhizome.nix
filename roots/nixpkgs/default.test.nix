{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) nixpkgs;

  t = rhizome.types;

  source = ../../tests/fixtures/nixpkgs;

  # Components that read the set, or its options, and say what `read`
  # makes of it.
  local =
    read:
    rhizome.module
      {
        name = "test";
        root = /test;
        path = /test/default.nix;
      }
      (
        define: self: {
          seen = define.collection { type = t.any; };

          reader = define.component {
            uses.pkgs = nixpkgs.pkgs;
            provides = { pkgs }: [ (self.seen (read pkgs)) ];
          };

          options-reader = define.component {
            uses = { inherit (nixpkgs) pkgs options; };
            provides = { pkgs, options }: [ (self.seen (read options)) ];
          };
        }
      );

  # What `read` finds in the set built for `members`.
  built =
    read: members:
    (rhizome.eval { name = "root"; } (
      nixpkgs.instance {
        inherit source;
        host-platform = "x86_64-linux";
      } ([ (local read).reader ] ++ members)
    )).collect
      (local read).seen;
in

{
  testSetIsBuiltForTheSystem = {
    expr = built (pkgs: pkgs.system) [ ];
    expected = [ "x86_64-linux" ];
  };

  testOverlaysApplyInOrder = {
    expr = built (pkgs: pkgs.greeting) [
      (nixpkgs.overlays (final: prev: { greeting = "hello"; }))
      (nixpkgs.overlays (final: prev: { greeting = "${prev.greeting}!"; }))
    ];

    expected = [ "hello!" ];
  };

  # Merging is left to nixpkgs, which is handed every piece.
  testConfigIsEveryPieceStated = {
    expr = built (pkgs: pkgs.config) [
      (nixpkgs.config { allowUnfreePackages = [ "steam" ]; })
      (nixpkgs.config { cudaSupport = true; })
    ];

    expected = [
      (lib.mkMerge [
        { allowUnfreePackages = [ "steam" ]; }
        { cudaSupport = true; }
      ])
    ];
  };

  testConfigIsEmptyUntilStated = {
    expr = built (pkgs: pkgs.config) [ ];
    expected = [ (lib.mkMerge [ ]) ];
  };

  testSetIsBuiltOnItsOwnPlatformUnlessToldOtherwise = {
    expr = built (pkgs: pkgs.stdenv) [ ];

    expected = [
      {
        buildPlatform.system = "x86_64-linux";
        hostPlatform.system = "x86_64-linux";
      }
    ];
  };

  testSetIsCrossCompiledFromTheBuildPlatform = {
    expr =
      (rhizome.eval { name = "root"; } (
        nixpkgs.instance {
          inherit source;
          host-platform = "aarch64-linux";
          build-platform = "x86_64-linux";
        } [ (local (pkgs: pkgs.stdenv)).reader ]
      )).collect
        (local (pkgs: pkgs.stdenv)).seen;

    expected = [
      {
        buildPlatform.system = "x86_64-linux";
        hostPlatform.system = "aarch64-linux";
      }
    ];
  };

  testBuildPlatformMatchingTheHostIsNative = {
    expr =
      (rhizome.eval { name = "root"; } (
        nixpkgs.instance {
          inherit source;
          host-platform = "x86_64-linux";
          build-platform = "x86_64-linux";
        } [ (local (options: options ? crossSystem)).options-reader ]
      )).collect
        (local (options: options ? crossSystem)).seen;

    expected = [ false ];
  };

  # A second set, from another source, is shaped like the first.
  testOptionsBuildAMatchingSet = {
    expr =
      let
        other = (
          rhizome.module
            {
              name = "test";
              root = /test;
              path = /test/other.nix;
            }
            (
              define: self: {
                seen = define.collection { type = t.any; };

                reader = define.component {
                  uses.options = nixpkgs.options;
                  provides =
                    { options }:
                    [
                      (self.seen (
                        let
                          pkgs = import source options;
                        in
                        {
                          inherit (pkgs) system greeting config;
                        }
                      ))
                    ];
                };
              }
            )
        );
      in
      (rhizome.eval { name = "root"; } (
        nixpkgs.instance
          {
            inherit source;
            host-platform = "x86_64-linux";
          }
          [
            (local (pkgs: pkgs.system)).reader
            other.reader
            (nixpkgs.overlays (final: prev: { greeting = "hello"; }))
            (nixpkgs.config { allowUnfreePackages = [ "steam" ]; })
          ]
      )).collect
        other.seen;

    expected = [
      {
        system = "x86_64-linux";
        greeting = "hello";
        config = lib.mkMerge [ { allowUnfreePackages = [ "steam" ]; } ];
      }
    ];
  };

  testSetMustBeRead = {
    expr =
      (rhizome.eval { name = "root"; } (
        nixpkgs.instance {
          inherit source;
          host-platform = "x86_64-linux";
        } [ ]
      )).routes;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/nixpkgs:unit: provides `rhizome/nixpkgs:pkgs`, which nothing in root > rhizome/nixpkgs:instance.x86_64-linux. uses";
    };
  };
}
