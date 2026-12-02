/**
  A user whose files and programs Home Manager sets up.
*/
{
  lib,
  types,
  host,
  root,
  define,
  ...
}:

let
  t = types;
in

{
  /**
    The Home Manager flake, where it is not the flake input named
    `home-manager`. Stated for a machine.
  */
  source = define.fact {
    scope = host.scope;
    type = t.optional t.attrs;
    default = null;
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
}
