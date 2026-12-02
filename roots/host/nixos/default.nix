/**
  A machine that runs NixOS.
*/
{
  lib,
  types,
  nixpkgs,
  root,
  self,
  define,
  ...
}:

let
  t = types;
  nixos = self;
in

{
  /**
    A NixOS module for the machine. Each is handed out naming the file of
    the component that stated it, so the module system's errors do too.
  */
  module = define.collection {
    scope = root.scope;
    type = t.module;
    combine = map ({ file, value }: lib.setDefaultModuleLocation file value);
  };

  /**
    What evaluates the machine: `inputs.nixpkgs.lib.nixosSystem`, or
    anything that takes `{ modules }` as it does.
  */
  builder = define.fact {
    scope = root.scope;
    type = t.function;
    allow-unread = true;
  };

  /**
    The machine, evaluated by its `builder`. For a machine inside a
    `nixpkgs.scope` instance, whose package set it is given.
  */
  configuration = define.derived {
    scope = root.scope;

    uses = {
      inherit (nixos) builder;
      modules = nixos.module;
      inherit (nixpkgs) host-platform pkgs;
    };

    value =
      {
        builder,
        modules,
        host-platform,
        pkgs,
      }:
      builder {
        modules = modules ++ [
          {
            nixpkgs = {
              inherit pkgs;
              hostPlatform = host-platform;
            };
          }
        ];
      };
  };
}
