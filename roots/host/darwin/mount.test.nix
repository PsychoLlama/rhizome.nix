{ rhizome, roots, ... }:

let
  inherit (roots) flake host nixpkgs;

  # Stands in for `lib.darwinSystem`: returns only what it was given.
  darwinSystem = arguments: {
    _type = "configuration";
    inherit (arguments) modules;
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
          instance = host.scope.instance (input: {
            label = input.name;
            type.name = host.name.type;
            includes = [ ];
          });
        }
      );

  # The flake's outputs, with `ava` on a package set of its own.
  outputs =
    members:
    (rhizome.eval { name = "root"; } [
      flake.unit

      (nixpkgs.instance {
        source = ../../../tests/fixtures/nixpkgs;
        host-platform = "aarch64-darwin";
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
            (host.darwin.builder darwinSystem)
            (host.darwin.module { services.tailscale.enable = true; })
            (nixpkgs.overlays (final: prev: { greeting = "hello"; }))
            host.darwin.mount.flake
          ]).darwinConfigurations.ava;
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
        [ { services.tailscale.enable = true; } ]
        {
          hostPlatform = "aarch64-darwin";
          greeting = "hello";
        }
      ];
    };
  };

  testNameIsRequired = {
    expr = (outputs [ host.darwin.mount.flake ]).darwinConfigurations;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/host:darwin.mount.flake: uses `rhizome/host:name`, which";
    };
  };

  testConfigurationNeedsABuilder = {
    expr =
      (outputs [
        (host.name "ava")
        host.darwin.mount.flake
      ]).darwinConfigurations.ava;

    expectedError = {
      type = "ThrownError";
      msg = "uses `rhizome/host:darwin.builder`, which";
    };
  };

  testConfigurationNeedsAPackageSet = {
    expr =
      (rhizome.eval { name = "root"; } (
        local.instance { name = "ava"; } [
          (host.name "ava")
          (host.darwin.builder darwinSystem)
          host.darwin.mount.flake
        ]
      )).collect
        flake.darwin-configuration;

    expectedError = {
      type = "ThrownError";
      msg = "rhizome/nixpkgs:(host-platform|pkgs)";
    };
  };
}
