/**
  A flake's outputs, stated by components. Whoever calls `eval` collects
  `output` and returns it from `outputs`.
*/
{
  lib,
  types,
  self,
  define,
  ...
}:

let
  t = types;
  flake = self;

  /**
    Merge attrsets stated in different files. Where several hold the same
    name, `descend` says whether to merge what they hold there; if not,
    the name was stated twice, which is an error naming the files.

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
    A collection of attrsets stated by name, bound for `path` in the
    outputs.

    # Type

    ```
    named :: [String] -> AttrSet -> Collection
    ```
  */
  named = path: definition: define.collection (definition // { combine = flake.lib.combine path; });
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
  };

  /**
    The flake's `inputs`.
  */
  inputs = define.fact { type = t.attrs; };

  /**
    Anything a flake returns: `{ checks.x86_64-linux.lint = …; }`.
    Statements merge down to the first value only one of them holds.
  */
  output = define.collection {
    type = t.attrs;
    combine = merge (lib.all (entry: groups entry.value)) [ ];
  };

  /**
    `overlays`, by name.
  */
  overlay = named [ "overlays" ] { type = t.attrs-of t.function; };

  /**
    `nixosConfigurations`, by name.
  */
  nixos-configuration = named [ "nixosConfigurations" ] { type = t.attrs-of t.attrs; };

  /**
    `darwinConfigurations`, by name.
  */
  darwin-configuration = named [ "darwinConfigurations" ] { type = t.attrs-of t.attrs; };

  /**
    `homeConfigurations`, by name.
  */
  home-configuration = named [ "homeConfigurations" ] { type = t.attrs-of t.attrs; };

  /**
    `rhizome.roots`, by name: what `rhizome.load` returned, for other
    flakes to build on.
  */
  root = named [ "rhizome" "roots" ] { type = t.attrs-of t.attrs; };

  /**
    `rhizome.evaluations`, by name: what `rhizome.eval` returned, for
    tools that query or draw a composition.
  */
  evaluation = named [ "rhizome" "evaluations" ] { type = t.attrs-of t.attrs; };

  /**
    `templates`, by name.
  */
  template = named [ "templates" ] {
    type = t.attrs-of {
      description = t.str;
      path = t.path;
    };
  };

  /**
    Offers what no system owns.
  */
  unit = define.component {
    uses = {
      nixos-configurations = flake.nixos-configuration;
      darwin-configurations = flake.darwin-configuration;
      home-configurations = flake.home-configuration;
      overlays = flake.overlay;
      roots = flake.root;
      evaluations = flake.evaluation;
      templates = flake.template;
    };

    provides =
      {
        nixos-configurations,
        darwin-configurations,
        home-configurations,
        overlays,
        roots,
        evaluations,
        templates,
      }:
      [
        (flake.output {
          nixosConfigurations = nixos-configurations;
          darwinConfigurations = darwin-configurations;
          homeConfigurations = home-configurations;
          rhizome = { inherit roots evaluations; };
          inherit overlays templates;
        })
      ];
  };
}
