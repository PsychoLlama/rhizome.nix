/**
  A user whose files and programs Home Manager sets up.
*/
{
  lib,
  types,
  nixpkgs,
  flake,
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
    The user's home, evaluated by Home Manager's
    `lib.homeManagerConfiguration`, apart from any machine. For a user
    inside a `nixpkgs.scope` instance, whose package set it is given.
    Home Manager is the flake input named `home-manager`. What it must
    be told, such as `home.username`, is left to the user's modules.
  */
  configuration = define.derived {
    scope = root.scope;

    uses = {
      inherit (flake) inputs;
      inherit (nixpkgs) pkgs;
      modules = home-manager.module;
    };

    value =
      {
        inputs,
        pkgs,
        modules,
      }:
      let
        homeManagerConfiguration =
          inputs.home-manager.lib.homeManagerConfiguration
            or (throw "rhizome: `${home-manager.configuration.name}` evaluates the home with `home-manager.lib.homeManagerConfiguration`, which `${flake.inputs.name}` does not have. Name the Home Manager flake input `home-manager`");
      in
      homeManagerConfiguration { inherit pkgs modules; };
  };
}
