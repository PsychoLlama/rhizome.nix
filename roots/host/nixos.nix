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
    The machine, evaluated by `lib.nixosSystem`. For a machine inside a
    `nixpkgs.scope` instance whose `source` is the nixpkgs flake: NixOS
    comes from there and is given that instance's package set.
  */
  configuration = define.derived {
    scope = root.scope;

    uses = {
      modules = nixos.module;
      inherit (nixpkgs) source host-platform pkgs;
    };

    value =
      {
        modules,
        source,
        host-platform,
        pkgs,
      }:
      let
        nixosSystem =
          source.lib.nixosSystem or (throw ''
            rhizome: `${nixos.configuration.name}` evaluates the machine with `lib.nixosSystem`, which only the nixpkgs flake has.
              `${nixpkgs.source.name}` is ${
                if lib.isAttrs source then "an attrset without it" else "a ${lib.typeOf source}"
              }. State the flake input: `source = inputs.nixpkgs`'');
      in
      nixosSystem {
        modules = modules ++ [
          {
            nixpkgs = {
              inherit pkgs;
              hostPlatform = host-platform;
            };
          }
        ];
      };
  };

  /**
    Offers the machine as the flake's `nixosConfigurations.<name>`.
  */
  export-to-flake = define.component {
    uses = {
      inherit (root) name;
      inherit (nixos) configuration;
    };

    provides = { name, configuration }: [ (flake.nixos-configuration { ${name} = configuration; }) ];
  };
}
