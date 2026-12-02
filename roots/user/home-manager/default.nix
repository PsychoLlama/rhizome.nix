/**
  A user whose files and programs Home Manager sets up.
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
  home-manager = self;
in

{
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
    What evaluates the user's home apart from any machine:
    `inputs.home-manager.lib.homeManagerConfiguration`, or anything
    that takes `{ pkgs, modules }` as it does.
  */
  builder = define.fact {
    scope = root.scope;
    type = t.function;
    allow-unread = true;
  };

  /**
    The user's home, evaluated by its `builder`. For a user inside a
    `nixpkgs.scope` instance, whose package set it is given. What Home
    Manager must be told, such as `home.username`, is left to the
    user's modules.
  */
  configuration = define.derived {
    scope = root.scope;

    uses = {
      inherit (home-manager) builder;
      inherit (nixpkgs) pkgs;
      modules = home-manager.module;
    };

    value =
      {
        builder,
        pkgs,
        modules,
      }:
      builder { inherit pkgs modules; };
  };
}
