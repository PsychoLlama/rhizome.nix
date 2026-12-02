/**
  Where a user's Home Manager modules go.
*/
{
  flake,
  host,
  root,
  self,
  define,
  ...
}:

let
  mount = self;
  inherit (root) home-manager;
in

{
  /**
    Hands the user's modules to their account on a NixOS machine, through
    Home Manager's NixOS module. For a user inside a `host.scope`
    instance. Home Manager is the flake input named `home-manager`. How
    it is set up on the machine, such as which package set it uses, is
    left to the machine's modules.
  */
  nixos = define.component {
    uses = {
      inherit (root) name;
      inherit (flake) inputs;
      modules = home-manager.module;
    };

    provides =
      {
        name,
        inputs,
        modules,
      }:
      [
        (host.nixos.module {
          imports = [
            (inputs.home-manager.nixosModules.home-manager
              or (throw "rhizome: `${mount.nixos.name}` imports `home-manager.nixosModules.home-manager`, which `${flake.inputs.name}` does not have. Name the Home Manager flake input `home-manager`")
            )
          ];

          home-manager.users.${name}.imports = modules;
        })
      ];
  };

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
