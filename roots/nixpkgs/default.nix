/**
  A package set, and what shapes it. Named after the `nixpkgs` options of NixOS.
*/
{
  lib,
  types,
  root,
  self,
  define,
  ...
}:

let
  t = types;
in

{
  /**
    Whatever owns one package set: a machine, or one system of a flake.
  */
  scope = define.scope { };

  /**
    The package set. A component that shapes it cannot also read it.
  */
  pkgs = define.fact {
    scope = self.scope;
    type = t.attrs;
  };

  /**
    `<nixpkgs>`: a path, or a flake input.
  */
  source = define.fact {
    scope = self.scope;
    type = t.either t.path t.attrs;
  };

  /**
    The platform the set is built for: `x86_64-linux`.
  */
  system = define.fact {
    scope = self.scope;
    type = t.str;
  };

  /**
    Applied in the order stated.
  */
  overlays = define.collection {
    scope = self.scope;
    type = t.function;
  };

  /**
    One package set, built for everything inside.
  */
  instance = self.scope.instance (input: {
    label = input.system;

    type = {
      source = self.source.type;
      system = self.system.type;
    };

    includes = [
      (self.source input.source)
      (self.system input.system)
      self.unit
    ];
  });

  /**
    What a set here is imported with, apart from its source: the system,
    the overlays and the `config`. For a second set built to match, such
    as another channel: `import other options`.
  */
  options = define.derived {
    scope = self.scope;

    uses = {
      system = self.system;
      overlays = self.overlays;
      inherit (root.config) allow-unfree-packages;
    };

    value =
      {
        system,
        overlays,
        allow-unfree-packages,
      }:
      {
        inherit system overlays;
        config.allowUnfreePredicate = pkg: lib.elem (lib.getName pkg) allow-unfree-packages;
      };
  };

  /**
    Builds the set. Included by `instance`; include it directly only where
    something else states `source` and `system`.
  */
  unit = define.component {
    uses = {
      source = self.source;
      options = self.options;
    };

    provides = { source, options }: [ (self.pkgs (import source options)) ];
  };
}
