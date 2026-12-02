/**
  What a flake returns, stated by components. Each collection is one
  output, stated by name: `(flake.export.packages { hello = …; })`.
*/
{
  lib,
  types,
  nixpkgs,
  root,
  define,
  ...
}:

let
  t = types;
  flake = root;

  /**
    A collection of attrsets stated by name, bound for `path` in the
    outputs.

    # Type

    ```
    named :: [String] -> AttrSet -> Collection
    ```
  */
  named = path: definition: define.collection (definition // { combine = flake.lib.combine path; });

  /**
    The same, for one system: bound for `<output>.<system>`.

    # Type

    ```
    system :: String -> Type -> Collection
    ```
  */
  system =
    output: type:
    named [ output ] {
      scope = nixpkgs.scope;
      type = t.attrs-of type;
    };

  # The outputs that have a collection, and what it is called under
  # `flake.export`.
  own = {
    packages = "packages";
    devShells = "dev-shells";
    checks = "checks";
    apps = "apps";
    legacyPackages = "legacy-packages";
    formatter = "formatter";
    overlays = "overlays";
    templates = "templates";
    nixosModules = "nixos-modules";
    darwinModules = "darwin-modules";
    homeModules = "home-modules";
    nixosConfigurations = "nixos-configurations";
    darwinConfigurations = "darwin-configurations";
    homeConfigurations = "home-configurations";
    rhizome = "rhizome";
  };
in

{
  /**
    An output with no collection of its own, by name:
    `{ lib.double = x: x * 2; }`. A name is stated once, and whole.
  */
  other = define.collection {
    type = t.attrs;

    combine =
      entries:
      let
        stated = flake.lib.combine [ ] entries;

        # The first statement of a name that has a collection.
        taken = lib.findFirst (
          entry: lib.any (name: own ? ${name}) (lib.attrNames entry.value)
        ) null entries;
        name = lib.findFirst (name: own ? ${name}) null (lib.attrNames taken.value);
      in
      if taken == null then
        stated
      else
        throw "rhizome: flake output `${name}` is stated as `flake.export.other`, in ${toString taken.file}. It has a collection of its own: `flake.export.${own.${name}}`";
  };

  /**
    `packages.<system>`.
  */
  packages = system "packages" t.path;

  /**
    `devShells.<system>`.
  */
  dev-shells = system "devShells" t.path;

  /**
    `checks.<system>`.
  */
  checks = system "checks" t.path;

  /**
    `apps.<system>`: `{ hello = { type = "app"; program = "…/bin/hello"; }; }`.
  */
  apps = system "apps" {
    type = t.str;
    program = t.str;
    meta = t.default t.attrs { };
  };

  /**
    `legacyPackages.<system>`. Unlike `packages`, what is under a name
    may be a set of packages.
  */
  legacy-packages = system "legacyPackages" t.any;

  /**
    `formatter.<system>`: one package, stated at most once for a system.
  */
  formatter = define.collection {
    scope = nixpkgs.scope;
    type = t.path;

    # A fact would say "at most once" by itself, but whether one was
    # stated could then only be told by evaluating the package, for every
    # system. The length of a list tells it for free.
    combine =
      entries:
      if lib.length entries > 1 then
        throw "rhizome: flake output `formatter` is stated more than once, in ${
          lib.concatMapStringsSep " and " (entry: toString entry.file) entries
        }"
      else
        map (entry: entry.value) entries;
  };

  /**
    `overlays`.
  */
  overlays = named [ "overlays" ] { type = t.attrs-of t.function; };

  /**
    `templates`.
  */
  templates = named [ "templates" ] {
    type = t.attrs-of {
      description = t.str;
      path = t.path;
    };
  };

  /**
    `nixosModules`.
  */
  nixos-modules = named [ "nixosModules" ] { type = t.attrs-of t.module; };

  /**
    `darwinModules`.
  */
  darwin-modules = named [ "darwinModules" ] { type = t.attrs-of t.module; };

  /**
    `homeModules`.
  */
  home-modules = named [ "homeModules" ] { type = t.attrs-of t.module; };

  /**
    `nixosConfigurations`.
  */
  nixos-configurations = named [ "nixosConfigurations" ] { type = t.attrs-of t.attrs; };

  /**
    `darwinConfigurations`.
  */
  darwin-configurations = named [ "darwinConfigurations" ] { type = t.attrs-of t.attrs; };

  /**
    `homeConfigurations`.
  */
  home-configurations = named [ "homeConfigurations" ] { type = t.attrs-of t.attrs; };
}
