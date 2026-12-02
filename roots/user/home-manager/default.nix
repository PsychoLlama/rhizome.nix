/**
  A user whose files and programs Home Manager sets up.
*/
{
  lib,
  types,
  root,
  define,
  ...
}:

let
  t = types;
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
}
