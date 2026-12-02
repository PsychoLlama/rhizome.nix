/**
  A machine that runs NixOS.
*/
{
  lib,
  types,
  nixpkgs,
  flake,
  root,
  self,
  define,
  ...
}:

let
  nixos = self;
in

{
  /**
    A NixOS module for the machine. Each is handed out naming the file of
    the component that stated it, so the module system's errors do too.
  */
  module = define.collection {
    scope = root.scope;
    type = types.module;
    combine = map ({ file, value }: lib.setDefaultModuleLocation file value);
  };

  /**
    The machine, evaluated: what `lib.nixosSystem` returns. For a machine
    inside a `nixpkgs.scope` instance. NixOS comes from that instance's
    `source` and is given its package set.
  */
  configuration = define.derived {
    scope = root.scope;

    uses = {
      modules = nixos.module;
      inherit (nixpkgs) source system pkgs;
    };

    value =
      {
        modules,
        source,
        system,
        pkgs,
      }:
      import (toString source + "/nixos/lib/eval-config.nix") {
        # The platform is a module's to say. Left unset, it is read from
        # the machine doing the evaluating.
        system = null;

        modules = modules ++ [
          {
            nixpkgs = {
              inherit pkgs;
              hostPlatform = system;
            };
          }
        ];
      };
  };

  /**
    Offers the machine as the flake's `nixosConfigurations.<name>`.
  */
  unit = define.component {
    uses = {
      inherit (root) name;
      inherit (nixos) configuration;
    };

    provides = { name, configuration }: [ (flake.nixos-configuration { ${name} = configuration; }) ];
  };
}
