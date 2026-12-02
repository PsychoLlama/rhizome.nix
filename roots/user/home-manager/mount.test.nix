{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots)
    flake
    host
    nixpkgs
    user
    ;

  t = rhizome.types;

  # Stands in for Home Manager's `homeManagerConfiguration`: returns
  # only what it was given.
  homeManagerConfiguration = arguments: {
    inherit (arguments) modules;
    inherit (arguments.pkgs) greeting;
  };

  # Stands in for Home Manager's NixOS and nix-darwin modules: the
  # options a user's modules are handed to, with nothing behind them.
  nixosModule =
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

          mac-builder = define.component {
            uses.modules = host.darwin.module;
            provides = { modules }: [ (self.seen (lib.evalModules { inherit modules; }).config.home-manager) ];
          };
        }
      );

  # What Home Manager is handed on a machine built by `builder` from
  # `platform.module`, holding `members`.
  handedOn =
    platform: builder: members:
    lib.head (
      (rhizome.eval { name = "root"; } (
        local.host { } (
          [
            builder
            (platform.module nixosModule)
          ]
          ++ members
        )
      )).collect
        local.seen
    );

  handed = handedOn host.nixos local.builder;

  # The flake's homes, with `members` on a package set of their own.
  homes =
    members:
    (
      (rhizome.eval { name = "root"; } [
        flake.unit

        (nixpkgs.instance {
          source = ../../../tests/fixtures/nixpkgs;
          host-platform = "x86_64-linux";
        } ([ (nixpkgs.overlays (final: prev: { greeting = "hello"; })) ] ++ members))
      ]).collect
        flake.output
    ).homeConfigurations;
in

{
  testHomeIsOfferedToTheFlake = {
    expr = homes [
      (local.user { name = "ada"; } [
        (user.home-manager.builder homeManagerConfiguration)
        (user.home-manager.module { home.username = "ada"; })
        user.home-manager.mount.flake
      ])
    ];

    expected.ada = {
      greeting = "hello";

      modules = [
        {
          _file = /test/default.nix;
          imports = [ { home.username = "ada"; } ];
        }
      ];
    };
  };

  testHomesOfOneNameCollide = {
    expr = homes [
      (local.host { } [
        (local.user { name = "ada"; } [
          (user.home-manager.builder homeManagerConfiguration)
          user.home-manager.mount.flake
        ])
      ])

      (local.host { } [
        (local.user { name = "ada"; } [
          (user.home-manager.builder homeManagerConfiguration)
          user.home-manager.mount.flake
        ])
      ])
    ];

    expectedError = {
      type = "ThrownError";
      msg = "flake output `homeConfigurations.ada` is stated more than once";
    };
  };

  testHomeNeedsABuilder = {
    expr = (homes [ (local.user { name = "ada"; } [ user.home-manager.mount.flake ]) ]).ada;

    expectedError = {
      type = "ThrownError";
      msg = "uses `rhizome/user:home-manager.builder`, which";
    };
  };

  testEachUserIsHandedTheirModules = {
    expr =
      (handed [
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

  testUserOnAMacIsHandedTheirModules = {
    expr =
      (handedOn host.darwin local.mac-builder [
        (local.user { name = "ada"; } [
          (user.home-manager.module { greeting = "hello"; })
          user.home-manager.mount.darwin
        ])
      ]).users;

    expected.ada.imports = [
      {
        _file = /test/default.nix;
        imports = [ { greeting = "hello"; } ];
      }
    ];
  };

  testMountMustMatchTheMachine = {
    expr = handed [ (local.user { name = "ada"; } [ user.home-manager.mount.darwin ]) ];

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/host:darwin.module`, which nothing in root";
    };
  };

  testModulesMustBeMounted = {
    expr = handed [ (local.user { name = "ada"; } [ (user.home-manager.module { }) ]) ];

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/user:home-manager.module`, which nothing in root";
    };
  };

  testFactsAreNotRequired = {
    expr =
      (rhizome.eval { name = "root"; } (local.host { } [ (local.user { name = "ada"; } [ ]) ])).collect
        local.seen;

    expected = [ ];
  };
}
