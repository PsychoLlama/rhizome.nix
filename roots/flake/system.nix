/**
  One system of a flake: a package set, and what the flake returns for
  that system.
*/
{
  lib,
  nixpkgs,
  root,
  self,
  define,
  ...
}:

let
  flake = root;
  system = self;
  inherit (flake) export;
in

{
  /**
    One system of the flake. It is a `nixpkgs.instance` that also exports
    what is stated inside it.
  */
  instance = nixpkgs.scope.instance (input: {
    label = input.system;

    type = {
      source = nixpkgs.source.type;
      system = nixpkgs.host-platform.type;
    };

    includes = [
      (nixpkgs.source input.source)
      (nixpkgs.host-platform input.system)
      nixpkgs.unit
      system.unit
    ];
  });

  /**
    Exports what was stated for this system, under its name. Included by
    `instance`.
  */
  unit = define.component {
    uses = {
      system = nixpkgs.host-platform;

      inherit (export)
        packages
        dev-shells
        checks
        apps
        legacy-packages
        formatter
        ;
    };

    provides =
      {
        system,
        packages,
        dev-shells,
        checks,
        apps,
        legacy-packages,
        formatter,
      }:
      [
        (export.outputs {
          packages.${system} = packages;
          devShells.${system} = dev-shells;
          checks.${system} = checks;
          apps.${system} = apps;
          legacyPackages.${system} = legacy-packages;
          formatter = lib.optionalAttrs (formatter != [ ]) { ${system} = lib.head formatter; };
        })
      ];
  };
}
