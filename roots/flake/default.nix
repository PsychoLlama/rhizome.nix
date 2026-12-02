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

  /**
    Merge attrsets stated in different places. Where several hold the same
    name, `descend` says whether to merge what they hold there; if not,
    the name was stated twice, which is an error naming the places.

    # Type

    ```
    merge :: ([{ file, value }] -> Bool) -> [String] -> [{ file, value :: AttrSet }] -> AttrSet
    ```
  */
  merge =
    descend: path: entries:
    lib.zipAttrsWith (
      name: stated:
      let
        here = path ++ [ name ];
      in
      if lib.length stated == 1 then
        (lib.head stated).value
      else if descend stated then
        merge descend here stated
      else
        throw "rhizome: flake output `${lib.showAttrPath here}` is stated more than once, in ${
          lib.concatMapStringsSep " and " (entry: toString entry.file) stated
        }"
    ) (map (entry: lib.mapAttrs (_: value: entry // { inherit value; }) entry.value) entries);

  /**
    Whether a value only groups other outputs, as `packages` and
    `packages.x86_64-linux` do. A derivation is an output, and so is
    anything typed, such as a NixOS configuration.

    # Type

    ```
    groups :: Any -> Bool
    ```
  */
  groups = value: lib.isAttrs value && !lib.isDerivation value && !(value ? _type);

  /**
    Merges down to the first value only one statement holds.

    # Type

    ```
    nested :: [{ file, value :: AttrSet }] -> AttrSet
    ```
  */
  nested = merge (lib.all (entry: groups entry.value)) [ ];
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
    combine = merge (_: false);

    /**
      The `combine` of `export.outputs`: statements merge down to the
      first value only one of them holds.

      # Type

      ```
      nested :: [{ file, value :: AttrSet }] -> AttrSet
      ```
    */
    inherit nested;
  };

  /**
    The flake's `inputs`.
  */
  inputs = define.fact { type = t.attrs; };

  /**
    What the flake returns: everything stated under `export`, as one
    attrset.
  */
  outputs = define.derived {
    uses = {
      inherit (export)
        outputs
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
    };

    value =
      {
        outputs,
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
      }:
      let
        # A statement of `export.outputs` may land where a collection
        # does. The error then names the two collections, as the files
        # were lost when each was combined.
        from = name: value: {
          file = "`flake.export.${name}`";
          inherit value;
        };
      in
      nested [
        (from "outputs" outputs)
        (from "overlays" { inherit overlays; })
        (from "templates" { inherit templates; })
        (from "nixos-modules" { nixosModules = nixos-modules; })
        (from "darwin-modules" { darwinModules = darwin-modules; })
        (from "home-modules" { homeModules = home-modules; })
        (from "nixos-configurations" { nixosConfigurations = nixos-configurations; })
        (from "darwin-configurations" { darwinConfigurations = darwin-configurations; })
        (from "home-configurations" { homeConfigurations = home-configurations; })
        (from "rhizome.roots" { rhizome.roots = roots; })
        (from "rhizome.evaluations" { rhizome.evaluations = evaluations; })
      ];
  };
}
