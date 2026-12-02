/**
  A machine that runs NixOS.
*/
{
  lib,
  types,
  nixpkgs,
  root,
  self,
  define,
  ...
}:

let
  t = types;
  nixos = self;
in

{
  /**
    A NixOS module for the machine. Each is handed out naming the file of
    the component that stated it, so the module system's errors do too.
  */
  module = define.collection {
    scope = root.scope;
    type = t.module;
    combine = map ({ file, value }: lib.setDefaultModuleLocation file value);
  };

  /**
    The nixpkgs flake that NixOS is taken from, where that is not the
    one the package set came from.
  */
  source = define.fact {
    scope = root.scope;
    type = t.optional t.attrs;
    default = null;
  };

  /**
    The machine, evaluated by `lib.nixosSystem`. For a machine inside a
    `nixpkgs.scope` instance, whose package set it is given. NixOS comes
    from `source`, or from that instance's `source`. Either way it must
    be the nixpkgs flake.
  */
  configuration = define.derived {
    scope = root.scope;

    uses = {
      inherit (nixos) source;
      modules = nixos.module;
      packages = nixpkgs.source;
      inherit (nixpkgs) host-platform pkgs;
    };

    value =
      {
        source,
        modules,
        packages,
        host-platform,
        pkgs,
      }:
      let
        stated = source != null;
        flake = if stated then source else packages;

        nixosSystem =
          flake.lib.nixosSystem or (throw ''
            rhizome: `${nixos.configuration.name}` evaluates the machine with `lib.nixosSystem`, which only the nixpkgs flake has.
              `${if stated then nixos.source.name else nixpkgs.source.name}` is ${
                if lib.isAttrs flake then "an attrset without it" else "a ${lib.typeOf flake}"
              }. State the flake input there${
                lib.optionalString (!stated) ", or as `${nixos.source.name}`"
              }: `inputs.nixpkgs`'');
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
}
