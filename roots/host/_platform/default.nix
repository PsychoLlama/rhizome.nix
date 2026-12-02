/**
  What every platform a machine can run has: modules for it, what
  evaluates them, and the result. A platform's `default.nix` is this
  file, so the definitions are named after that platform.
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
  platform = self;
in

{
  /**
    A module for the machine. Each is handed out naming the file of the
    component that stated it, so the module system's errors do too.
  */
  module = define.collection {
    scope = root.scope;
    type = t.module;
    combine = map ({ file, value }: lib.setDefaultModuleLocation file value);
  };

  /**
    What evaluates the machine: a function that takes `{ modules }`.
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
      inherit (platform) builder;
      modules = platform.module;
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
