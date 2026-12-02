/**
  What a flake returns once for each system.
*/
{
  types,
  nixpkgs,
  root,
  self,
  define,
  ...
}:

let
  t = types;
  per-system = self;

  /**
    A collection of derivations stated by name, bound for
    `<output>.<system>`.

    # Type

    ```
    named :: String -> Collection
    ```
  */
  named =
    output:
    define.collection {
      scope = nixpkgs.scope;
      type = t.attrs-of t.path;
      combine = root.lib.combine [ output ];
    };
in

{
  /**
    `packages.<system>`, by name.
  */
  package = named "packages";

  /**
    `devShells.<system>`, by name.
  */
  dev-shell = named "devShells";

  /**
    One system of the flake. It is a `nixpkgs.instance` that also offers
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
      per-system.unit
    ];
  });

  /**
    Offers what was stated for this system. Included by `instance`.
  */
  unit = define.component {
    uses = {
      system = nixpkgs.host-platform;
      packages = per-system.package;
      shells = per-system.dev-shell;
    };

    provides =
      {
        system,
        packages,
        shells,
      }:
      [
        (root.output {
          packages.${system} = packages;
          devShells.${system} = shells;
        })
      ];
  };
}
