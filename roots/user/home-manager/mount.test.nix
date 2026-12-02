{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) flake host user;

  t = rhizome.types;

  # Stands in for the Home Manager flake: the options a user's modules
  # are handed to, with nothing behind them.
  home-manager.nixosModules.home-manager =
    { lib, ... }:
    {
      options.home-manager = {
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

  # What Home Manager is handed on a machine holding `members`, in a
  # flake with these `inputs`.
  handed =
    inputs: members:
    lib.head (
      (rhizome.eval { name = "root"; } [
        (flake.inputs inputs)
        (local.host { } ([ local.builder ] ++ members))
      ]).collect
        local.seen
    );
in

{
  testEachUserIsHandedTheirModules = {
    expr =
      (handed { inherit home-manager; } [
        (local.user { name = "ada"; } [
          (user.home-manager.module { greeting = "hello"; })
          user.home-manager.mount.nixos
        ])

        (local.user { name = "bob"; } [
          (user.home-manager.module { greeting = "hey"; })
          user.home-manager.mount.nixos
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

  testModulesMustBeMounted = {
    expr = handed { inherit home-manager; } [
      (local.user { name = "ada"; } [ (user.home-manager.module { }) ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/user:home-manager.module`, which nothing in root";
    };
  };

  testHomeManagerMustBeAFlakeInput = {
    expr = handed { } [ (local.user { name = "ada"; } [ user.home-manager.mount.nixos ]) ];

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/user:home-manager.mount.nixos` imports `home-manager.nixosModules.home-manager`, which `rhizome/flake:inputs` does not have. Name the Home Manager flake input `home-manager`";
    };
  };

  testInputMustBeTheHomeManagerFlake = {
    expr = handed { home-manager = { }; } [
      (local.user { name = "ada"; } [ user.home-manager.mount.nixos ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "which `rhizome/flake:inputs` does not have";
    };
  };

  testFactsAreNotRequired = {
    expr =
      (rhizome.eval { name = "root"; } (local.host { } [ (local.user { name = "ada"; } [ ]) ])).collect
        local.seen;

    expected = [ ];
  };
}
