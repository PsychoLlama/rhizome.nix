/**
  A user whose files and programs Home Manager sets up.
*/
{
  lib,
  types,
  host,
  root,
  self,
  define,
  ...
}:

let
  t = types;
  home-manager = self;
in

{
  /**
    Home Manager itself, as a flake input. Stated for a machine.
  */
  source = define.fact {
    scope = host.scope;
    type = t.attrs;
    allow-unread = true;
  };

  /**
    A Home Manager module for the user. Each is handed out naming the
    file of the component that stated it.
  */
  module = define.collection {
    scope = root.scope;
    type = t.module;
    combine = map ({ file, value }: lib.setDefaultModuleLocation file value);
  };

  /**
    Hands the user's modules to their account on a NixOS machine, through
    Home Manager's NixOS module. For a user inside a `host.scope`
    instance that states `source`. How Home Manager is set up there, such
    as which package set it uses, is left to the machine's modules.
  */
  install-on-nixos = define.component {
    uses = {
      inherit (root) name;
      inherit (home-manager) source;
      modules = home-manager.module;
    };

    provides =
      {
        name,
        source,
        modules,
      }:
      [
        (host.nixos.module {
          imports = [
            (source.nixosModules.home-manager
              or (throw "rhizome: `${home-manager.install-on-nixos.name}` imports `nixosModules.home-manager`, which `${home-manager.source.name}` does not have. State the flake input: `(${home-manager.source.name} inputs.home-manager)`")
            )
          ];

          home-manager.users.${name}.imports = modules;
        })
      ];
  };
}
