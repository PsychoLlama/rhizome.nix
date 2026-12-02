/**
  A flake, as components see it: `inputs` to read, and `export` to state
  what it returns. Whoever calls `eval` collects `outputs` and returns it
  from the flake.
*/
{
  lib,
  types,
  root,
  define,
  ...
}:

let
  t = types;
  flake = root;
  inherit (flake) export;

  # Told by its names, so that nothing it holds is evaluated.
  empty = value: lib.attrNames value == [ ];
  present = lib.filterAttrs (_: value: !empty value);
in

{
  lib = {
    /**
      A `combine` for a collection of attrsets stated by name. A name may
      be stated once. `path` is where the result lands in the outputs,
      for errors.

      # Type

      ```
      combine :: [String] -> [{ file, value :: AttrSet }] -> AttrSet
      ```
    */
    combine =
      path: entries:
      lib.zipAttrsWith (
        name: stated:
        if lib.length stated == 1 then
          (lib.head stated).value
        else
          throw "rhizome: flake output `${
            lib.showAttrPath (path ++ [ name ])
          }` is stated more than once, in ${
            lib.concatMapStringsSep " and " (entry: toString entry.file) stated
          }"
      ) (map (entry: lib.mapAttrs (_: value: entry // { inherit value; }) entry.value) entries);
  };

  /**
    The flake's `inputs`.
  */
  inputs = define.fact { type = t.attrs; };

  /**
    What the flake returns: everything stated under `export`, as one
    attrset. An output nothing was exported to is left out.
  */
  outputs = define.derived {
    uses = {
      inherit (export)
        other
        overlays
        templates
        nixos-modules
        darwin-modules
        home-modules
        nixos-configurations
        darwin-configurations
        home-configurations
        ;

      inherit (export.rhizome) roots evaluations;
      systems = flake.system.exported;
    };

    value =
      {
        other,
        overlays,
        templates,
        nixos-modules,
        darwin-modules,
        home-modules,
        nixos-configurations,
        darwin-configurations,
        home-configurations,
        roots,
        evaluations,
        systems,
      }:
      let
        # One output across the systems, under the name of each that
        # exported to it.
        each = name: present (lib.mapAttrs (_: exported: exported.${name}) systems);
      in
      present {
        packages = each "packages";
        devShells = each "dev-shells";
        checks = each "checks";
        apps = each "apps";
        legacyPackages = each "legacy-packages";
        formatter = lib.mapAttrs (_: lib.head) (
          lib.filterAttrs (_: stated: stated != [ ]) (lib.mapAttrs (_: exported: exported.formatter) systems)
        );

        inherit overlays templates;
        nixosModules = nixos-modules;
        darwinModules = darwin-modules;
        homeModules = home-modules;
        nixosConfigurations = nixos-configurations;
        darwinConfigurations = darwin-configurations;
        homeConfigurations = home-configurations;
        rhizome = present { inherit roots evaluations; };
      }
      # `export.other` refuses the names above, so nothing is replaced.
      // other;
  };
}
