{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) host user;

  t = rhizome.types;

  # Stands in for the Home Manager flake: the options a user's modules
  # are handed to, with nothing behind them.
  source.nixosModules.home-manager =
    { lib, ... }:
    {
      options.home-manager = {
        useGlobalPkgs = lib.mkOption { type = lib.types.bool; };
        useUserPackages = lib.mkOption { type = lib.types.bool; };

        # Each user's modules, as they were handed over.
        users = lib.mkOption { type = lib.types.attrsOf (lib.types.attrsOf lib.types.raw); };
      };
    };

  local =
    rhizome.module
      {
        name = "test";
        root = /test;
        path = /test/default.nix;
      }
      (
        define: self: {
          seen = define.collection { type = t.any; };

          host = host.scope.instance { };

          user = user.scope.instance (input: {
            label = input.name;
            type.name = user.name.type;
            includes = [ (user.name input.name) ];
          });

          # Stands in for whoever builds the machine.
          builder = define.component {
            uses.modules = host.nixos.module;
            provides = { modules }: [ (self.seen (lib.evalModules { inherit modules; }).config.home-manager) ];
          };
        }
      );

  # What Home Manager is handed on a machine holding `members`.
  handed =
    members:
    lib.head (
      (rhizome.eval { name = "root"; } (local.host { } ([ local.builder ] ++ members))).collect local.seen
    );
in

{
  testUnitHandsEachUserTheirModules = {
    expr =
      (handed [
        (user.home-manager.source source)

        (local.user { name = "ada"; } [
          (user.home-manager.module { greeting = "hello"; })
          user.home-manager.nixos
        ])

        (local.user { name = "bob"; } [
          (user.home-manager.module { greeting = "hey"; })
          user.home-manager.nixos
        ])
      ]).users;

    expected = {
      ada.imports = [
        {
          _file = /test/default.nix;
          imports = [ { greeting = "hello"; } ];
        }
      ];

      bob.imports = [
        {
          _file = /test/default.nix;
          imports = [ { greeting = "hey"; } ];
        }
      ];
    };
  };

  testMachinePackageSetIsUsedUnlessSaidOtherwise = {
    expr =
      let
        home-manager = handed [
          (user.home-manager.source source)
          (host.nixos.module { home-manager.useUserPackages = false; })
          (local.user { name = "ada"; } [ user.home-manager.nixos ])
        ];
      in
      {
        inherit (home-manager) useGlobalPkgs useUserPackages;
      };

    expected = {
      useGlobalPkgs = true;
      useUserPackages = false;
    };
  };

  testModulesMustBeHandedOver = {
    expr = handed [
      (local.user { name = "ada"; } [ (user.home-manager.module { }) ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/user:home-manager.module`, which nothing in root";
    };
  };

  testUnitNeedsASource = {
    expr = handed [ (local.user { name = "ada"; } [ user.home-manager.nixos ]) ];

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/user:home-manager.nixos: uses `rhizome/user:home-manager.source`, which";
    };
  };

  testSourceMustBeTheFlake = {
    expr = handed [
      (user.home-manager.source { outPath = /home-manager; })
      (local.user { name = "ada"; } [ user.home-manager.nixos ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/user:home-manager.nixos` imports `nixosModules.home-manager`, which `rhizome/user:home-manager.source` does not have";
    };
  };

  testFactsAreNotRequired = {
    expr =
      (rhizome.eval { name = "root"; } (local.host { } [ (local.user { name = "ada"; } [ ]) ])).collect
        local.seen;
    expected = [ ];
  };
}
