/**
  A machine that runs NixOS.
*/
{
  lib,
  types,
  root,
  define,
  ...
}:

{
  /**
    A NixOS module for the machine. Each is handed out naming the file of
    the component that stated it, so the module system's errors do too.
  */
  module = define.collection {
    scope = root.scope;
    type = types.module;
    combine = map ({ file, value }: lib.setDefaultModuleLocation file value);
  };
}
