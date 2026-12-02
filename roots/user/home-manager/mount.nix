/**
  Where a user's Home Manager modules go.
*/
{
  flake,
  host,
  root,
  define,
  ...
}:

let
  inherit (root) home-manager;

  /**
    A component that hands the user's modules to their account on a
    machine, through Home Manager's module for its platform. `module`
    is that platform's collection.

    # Type

    ```
    onto :: Collection -> Component
    ```
  */
  onto =
    module:
    define.component {
      uses = {
        inherit (root) name;
        modules = home-manager.module;
      };

      provides = { name, modules }: [ (module { home-manager.users.${name}.imports = modules; }) ];
    };
in

{
  /**
    Hands the user's modules to their account on a NixOS machine. For a
    user inside a `host.scope` instance whose modules import Home
    Manager's: `inputs.home-manager.nixosModules.home-manager`.
  */
  nixos = onto host.nixos.module;

  /**
    Hands the user's modules to their account on a Mac managed by
    nix-darwin. For a user inside a `host.scope` instance whose modules
    import Home Manager's: `inputs.home-manager.darwinModules.home-manager`.
  */
  darwin = onto host.darwin.module;

  /**
    Offers the user's home as the flake's `homeConfigurations.<name>`.
    Two users of one name, on different machines, are an error: give
    each its own name there with a component of your own.
  */
  flake = define.component {
    uses = {
      inherit (root) name;
      inherit (home-manager) configuration;
    };

    provides = { name, configuration }: [ (flake.home-configuration { ${name} = configuration; }) ];
  };
}
