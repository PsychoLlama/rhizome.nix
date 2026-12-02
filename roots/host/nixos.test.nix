{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) flake host nixpkgs;

  # Stands in for the nixpkgs flake: a package set to import, and a
  # `nixosSystem` that returns only what it was given.
  source = {
    outPath = ../../tests/fixtures/nixpkgs;

    lib.nixosSystem = arguments: {
      _type = "configuration";
      inherit (arguments) modules;
    };
  };

  t = rhizome.types;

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

          instance = host.scope.instance (input: {
            label = input.name;
            type.name = t.str;
            includes = [ ];
          });

          ssh = define.component {
            provides = [ (host.nixos.module { services.openssh.enable = true; }) ];
          };

          # Stands in for whoever builds the machine.
          builder = define.component {
            uses.modules = host.nixos.module;
            provides = { modules }: [ (self.seen modules) ];
          };

          greeter = define.component {
            uses.name = host.name;
            provides = { name }: [ (self.seen "hello ${name}") ];
          };
        }
      );

  tree = members: rhizome.eval { name = "root"; } (local.instance { name = "ava"; } members);

  # The flake's outputs, with `ava` on a package set of its own.
  outputs = outputsFrom source;

  outputsFrom =
    source: members:
    (rhizome.eval { name = "root"; } [
      flake.unit

      (nixpkgs.instance {
        inherit source;
        host-platform = "x86_64-linux";
      } [ (local.instance { name = "ava"; } members) ])
    ]).collect
      flake.output;
in

{
  testModulesNameWhoStatedThem = {
    expr =
      (tree [
        local.ssh
        local.builder
      ]).collect
        local.seen;

    expected = [
      [
        {
          _file = /test/default.nix;
          imports = [ { services.openssh.enable = true; } ];
        }
      ]
    ];
  };

  testModuleSystemAcceptsThem = {
    expr =
      (lib.evalModules {
        modules = lib.head (
          (tree [
            (host.nixos.module { options.greeting = lib.mkOption { type = lib.types.str; }; })
            (host.nixos.module { greeting = "hello"; })
            local.builder
          ]).collect
            local.seen
        );
      }).config.greeting;

    expected = "hello";
  };

  testModulesMustBeRead = {
    expr = (tree [ local.ssh ]).routes;

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/host:nixos.module`, which nothing in root";
    };
  };

  testModulesStayOnTheirMachine = {
    expr = (rhizome.eval { name = "root"; } [ (host.nixos.module { }) ]).routes;

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/host:nixos.module` outside a `rhizome/host:scope` instance";
    };
  };

  testMachineIsExportedToTheFlake = {
    expr =
      let
        machine =
          (outputs [
            (host.name "ava")
            (host.nixos.module { services.openssh.enable = true; })
            (nixpkgs.overlays (final: prev: { greeting = "hello"; }))
            host.nixos.export-to-flake
          ]).nixosConfigurations.ava;
      in
      {
        inherit (machine) _type;

        modules = map (
          module:
          if module ? nixpkgs then
            {
              inherit (module.nixpkgs) hostPlatform;
              inherit (module.nixpkgs.pkgs) greeting;
            }
          else
            module.imports
        ) machine.modules;
      };

    expected = {
      _type = "configuration";

      modules = [
        [ { services.openssh.enable = true; } ]
        {
          hostPlatform = "x86_64-linux";
          greeting = "hello";
        }
      ];
    };
  };

  testExportNeedsAName = {
    expr = (outputs [ host.nixos.export-to-flake ]).nixosConfigurations;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/host:nixos.export-to-flake: uses `rhizome/host:name`, which";
    };
  };

  testConfigurationNeedsTheNixpkgsFlake = {
    expr =
      (outputsFrom source.outPath [
        (host.name "ava")
        host.nixos.export-to-flake
      ]).nixosConfigurations.ava;

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/host:nixos.configuration` evaluates the machine with `lib.nixosSystem`, which only the nixpkgs flake has.\n  `rhizome/nixpkgs:source` is a path. State the flake input";
    };
  };

  testConfigurationNeedsAPackageSet = {
    expr =
      (tree [
        (host.name "ava")
        host.nixos.export-to-flake
      ]).collect
        flake.nixos-configuration;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/nixpkgs:(source|host-platform|pkgs)";
    };
  };

  testNameIsNotRequired = {
    expr = (tree [ ]).collect local.seen;
    expected = [ ];
  };

  testNameIsRequiredByItsReader = {
    expr = (tree [ local.greeter ]).collect local.seen;

    expectedError = {
      type = "ThrownError";
      msg = "test:greeter: uses `rhizome/host:name`, which";
    };
  };

  testNameReachesItsReader = {
    expr =
      (tree [
        (host.name "ava")
        local.greeter
      ]).collect
        local.seen;

    expected = [ "hello ava" ];
  };
}
