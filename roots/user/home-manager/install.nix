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
  install = self;
  inherit (root) home-manager;
in

{
  /**
    Hands the user's modules to their account on a NixOS machine, through
    Home Manager's NixOS module. For a user inside a `host.scope`
    instance. Home Manager is `source`, or the flake input named
    `home-manager`. How it is set up on the machine, such as which
    package set it uses, is left to the machine's modules.
  */
  nixos = define.component {
    uses = {
      inherit (root) name;
      inherit (home-manager) source;
      inherit (flake) inputs;
      modules = home-manager.module;
    };

    provides =
      {
        name,
        source,
        inputs,
        modules,
      }:
      let
        stated = source != null;

        chosen =
          if stated then
            source
          else
            inputs.home-manager
              or (throw "rhizome: `${install.nixos.name}` needs the Home Manager flake, and `${flake.inputs.name}` has no `home-manager`. State it: `(${home-manager.source.name} inputs.<name>)`");
      in
      [
        (host.nixos.module {
          imports = [
            (chosen.nixosModules.home-manager
              or (throw "rhizome: `${install.nixos.name}` imports `nixosModules.home-manager`, which ${
                if stated then "`${home-manager.source.name}`" else "the `home-manager` in `${flake.inputs.name}`"
              } does not have. It must be the Home Manager flake")
            )
          ];

          home-manager.users.${name}.imports = modules;
        })
      ];
  };
}
