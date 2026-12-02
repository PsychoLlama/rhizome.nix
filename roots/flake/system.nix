/**
  One system of a flake: a package set, and what the flake returns for
  that system.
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
    What each system exported, by system. Stated by `unit` and read by
    `flake.outputs`.
  */
  exported = define.collection {
    type = {
      system = t.str;
      packages = t.attrs;
      dev-shells = t.attrs;
      checks = t.attrs;
      apps = t.attrs;
      legacy-packages = t.attrs;
      formatter = t.list t.path;
    };

    combine =
      entries:
      lib.zipAttrsWith (
        name: stated:
        if lib.length stated == 1 then
          lib.head stated
        else
          throw "rhizome: flake system `${name}` has ${toString (lib.length stated)} instances. What they export would land in one place"
      ) (map (entry: { ${entry.value.system} = entry.value; }) entries);
  };

  /**
    Hands what was stated for this system to `flake.outputs`. Included
    by `instance`.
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

    provides = exported: [ (system.exported exported) ];
  };
}
