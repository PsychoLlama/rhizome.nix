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
  source.nixosModules.home-manager =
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

  # What Home Manager is handed on a machine holding `members`.
  handed = handedWith { };

  handedWith =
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
      (handed [
        (user.home-manager.source source)

        (local.user { name = "ada"; } [
          (user.home-manager.module { greeting = "hello"; })
          user.home-manager.install.nixos
        ])

        (local.user { name = "bob"; } [
          (user.home-manager.module { greeting = "hey"; })
          user.home-manager.install.nixos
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

  testModulesMustBeHandedOver = {
    expr = handed [
      (local.user { name = "ada"; } [ (user.home-manager.module { }) ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/user:home-manager.module`, which nothing in root";
    };
  };

  testSourceIsGuessedFromTheFlakeInputs = {
    expr =
      (handedWith { home-manager = source; } [
        (local.user { name = "ada"; } [
          (user.home-manager.module { greeting = "hello"; })
          user.home-manager.install.nixos
        ])
      ]).users.ada.imports;

    expected = [
      {
        _file = /test/default.nix;
        imports = [ { greeting = "hello"; } ];
      }
    ];
  };

  testStatedSourceWinsOverTheFlakeInputs = {
    expr =
      (handedWith { home-manager = { }; } [
        (user.home-manager.source source)
        (local.user { name = "ada"; } [ user.home-manager.install.nixos ])
      ]).users;

    expected = {
      ada.imports = [ ];
    };
  };

  testInstallNeedsASource = {
    expr = handed [ (local.user { name = "ada"; } [ user.home-manager.install.nixos ]) ];

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/user:home-manager.install.nixos` needs the Home Manager flake, and `rhizome/flake:inputs` has no `home-manager`. State it: `.rhizome/user:home-manager.source inputs.<name>.`";
    };
  };

  testGuessedSourceMustBeTheFlake = {
    expr = handedWith { home-manager = { }; } [
      (local.user { name = "ada"; } [ user.home-manager.install.nixos ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "imports `nixosModules.home-manager`, which the `home-manager` in `rhizome/flake:inputs` does not have";
    };
  };

  testStatedSourceMustBeTheFlake = {
    expr = handed [
      (user.home-manager.source { outPath = /home-manager; })
      (local.user { name = "ada"; } [ user.home-manager.install.nixos ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "imports `nixosModules.home-manager`, which `rhizome/user:home-manager.source` does not have";
    };
  };

  testFactsAreNotRequired = {
    expr =
      (rhizome.eval { name = "root"; } (local.host { } [ (local.user { name = "ada"; } [ ]) ])).collect
        local.seen;
    expected = [ ];
  };
}
