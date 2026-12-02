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
  nixpkgs = self;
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
    scope = nixpkgs.scope;
    type = t.attrs;
  };

  /**
    `<nixpkgs>`: a path, or a flake input.
  */
  source = define.fact {
    scope = nixpkgs.scope;
    type = t.either t.path t.attrs;
  };

  /**
    The platform the set is built for and runs on: `x86_64-linux`.
  */
  host-platform = define.fact {
    scope = nixpkgs.scope;
    type = t.str;
  };

  /**
    Applied in the order stated.
  */
  overlays = define.collection {
    scope = nixpkgs.scope;
    type = t.function;
  };

  /**
    One package set, built for everything inside.
  */
  instance = nixpkgs.scope.instance (input: {
    label = input.host-platform;

    type = {
      source = nixpkgs.source.type;
      host-platform = nixpkgs.host-platform.type;
    };

    includes = [
      (nixpkgs.source input.source)
      (nixpkgs.host-platform input.host-platform)
      nixpkgs.unit
    ];
  });

  /**
    What a set here is imported with, apart from its source: the platform,
    the overlays and the `config`. For a second set built to match, such
    as another channel: `import other options`.
  */
  options = define.derived {
    scope = nixpkgs.scope;

    uses = {
      inherit (nixpkgs) host-platform;
      overlays = nixpkgs.overlays;
      inherit (root.config) allow-unfree-packages;
    };

    value =
      {
        host-platform,
        overlays,
        allow-unfree-packages,
      }:
      {
        system = host-platform;
        inherit overlays;
        config.allowUnfreePredicate = pkg: lib.elem (lib.getName pkg) allow-unfree-packages;
      };
  };

  /**
    Builds the set. Included by `instance`; include it directly only where
    something else states `source` and `host-platform`.
  */
  unit = define.component {
    uses = {
      source = nixpkgs.source;
      options = nixpkgs.options;
    };

    provides = { source, options }: [ (nixpkgs.pkgs (import source options)) ];
  };
}
