{ rhizome, roots, ... }:

let
  inherit (roots) nixpkgs;

  t = rhizome.types;

  source = ../../tests/fixtures/nixpkgs;

  # A unit that reads the set and says what `read` makes of it.
  local =
    read:
    rhizome.module
      {
        root = /test;
        path = /test/default.nix;
      }
      (
        define: self: {
          seen = define.collection { type = t.any; };

          reader = define.unit {
            uses.set = nixpkgs.set;
            provides = { set }: [ (self.seen (read set)) ];
          };
        }
      );

  # What `read` finds in the set built for `members`.
  built =
    read: members:
    (rhizome.eval { } (
      nixpkgs.instance {
        inherit source;
        system = "x86_64-linux";
      } ([ (local read).reader ] ++ members)
    )).collect
      (local read).seen;
in

{
  testSetIsBuiltForTheSystem = {
    expr = built (set: set.system) [ ];
    expected = [ "x86_64-linux" ];
  };

  testOverlaysApplyInOrder = {
    expr = built (set: set.greeting) [
      (nixpkgs.overlays (final: prev: { greeting = "hello"; }))
      (nixpkgs.overlays (final: prev: { greeting = "${prev.greeting}!"; }))
    ];

    expected = [ "hello!" ];
  };

  testOnlyNamedUnfreePackagesAreAllowed = {
    expr = built (
      set:
      map set.allows [
        "steam"
        "slack"
      ]
    ) [ (nixpkgs.config.unfree-packages "steam") ];

    expected = [
      [
        true
        false
      ]
    ];
  };

  testSetMustBeRead = {
    expr =
      (rhizome.eval { } (
        nixpkgs.instance {
          inherit source;
          system = "x86_64-linux";
        } [ ]
      )).routes;

    expectedError = {
      type = "ThrownError";
      msg = "provides `set`, which nothing in .* uses";
    };
  };
}
