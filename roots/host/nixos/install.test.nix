{ rhizome, roots, ... }:

let
  inherit (roots) flake host nixpkgs;

  # Stands in for the nixpkgs flake: a package set to import, and a
  # `nixosSystem` that returns only what it was given.
  source = {
    outPath = ../../../tests/fixtures/nixpkgs;

    lib.nixosSystem = arguments: {
      _type = "configuration";
      inherit (arguments) modules;
    };
  };

  # Stands in for another nixpkgs flake, told apart by what it returns.
  other.lib.nixosSystem = arguments: { _type = "other"; };

  local =
    rhizome.module
      {
        name = "test";
        root = /test;
        path = /test/default.nix;
      }
      (
        define: self: {
          instance = host.scope.instance (input: {
            label = input.name;
            type.name = host.name.type;
            includes = [ ];
          });
        }
      );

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
  testMachineIsOfferedToTheFlake = {
    expr =
      let
        machine =
          (outputs [
            (host.name "ava")
            (host.nixos.module { services.openssh.enable = true; })
            (nixpkgs.overlays (final: prev: { greeting = "hello"; }))
            host.nixos.install.flake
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

  testNameIsRequired = {
    expr = (outputs [ host.nixos.install.flake ]).nixosConfigurations;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/host:nixos.install.flake: uses `rhizome/host:name`, which";
    };
  };

  testConfigurationNeedsTheNixpkgsFlake = {
    expr =
      (outputsFrom source.outPath [
        (host.name "ava")
        host.nixos.install.flake
      ]).nixosConfigurations.ava;

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/host:nixos.configuration` evaluates the machine with `lib.nixosSystem`, which only the nixpkgs flake has.\n  `rhizome/nixpkgs:source` is a path. State the flake input";
    };
  };

  testConfigurationNeedsAPackageSet = {
    expr =
      (rhizome.eval { name = "root"; } (
        local.instance { name = "ava"; } [
          (host.name "ava")
          host.nixos.install.flake
        ]
      )).collect
        flake.nixos-configuration;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/nixpkgs:(source|host-platform|pkgs)";
    };
  };

  testNixosComesFromItsOwnSourceWhenStated = {
    expr =
      (outputs [
        (host.name "ava")
        (host.nixos.source other)
        host.nixos.install.flake
      ]).nixosConfigurations.ava._type;

    expected = "other";
  };

  testStatedSourceNeedsTheNixpkgsFlake = {
    expr =
      (outputs [
        (host.name "ava")
        (host.nixos.source { })
        host.nixos.install.flake
      ]).nixosConfigurations.ava;

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/host:nixos.source` is an attrset without it. State the flake input there: `inputs.nixpkgs`";
    };
  };
}
