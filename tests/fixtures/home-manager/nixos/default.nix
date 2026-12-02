/**
  Stands in for Home Manager's NixOS module: the options a user's
  modules are handed to, with nothing behind them.
*/
{ lib, ... }:

let
  t = lib.types;
in

{
  options.home-manager = {
    useGlobalPkgs = lib.mkOption { type = t.bool; };
    useUserPackages = lib.mkOption { type = t.bool; };

    # Each user's modules, as they were handed over.
    users = lib.mkOption { type = t.attrsOf (t.attrsOf t.raw); };
  };
}
