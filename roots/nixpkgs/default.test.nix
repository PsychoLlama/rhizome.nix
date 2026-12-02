{ rhizome, roots, ... }:

let
  inherit (roots) nixpkgs;

  t = rhizome.types;

  source = ../../tests/fixtures/nixpkgs;

  # A component that reads the set and says what `read` makes of it.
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

  testOnlyNamedUnfreePackagesAreAllowed = {
    expr = built (
      pkgs:
      map pkgs.allows [
        "steam"
        "slack"
      ]
    ) [ (nixpkgs.config.allow-unfree-packages "steam") ];

    expected = [
      [
        true
        false
      ]
    ];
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
                          inherit (pkgs) system greeting;
                          steam = pkgs.allows "steam";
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
            (nixpkgs.config.allow-unfree-packages "steam")
          ]
      )).collect
        other.seen;

    expected = [
      {
        system = "x86_64-linux";
        greeting = "hello";
        steam = true;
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
