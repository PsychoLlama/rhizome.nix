/**
  Stands in for `<nixpkgs>`: a package set that is only what it was
  imported with, after its overlays.
*/
{
  system,
  overlays,
  config,
}:

let
  base = {
    inherit system;
    allows = name: config.allowUnfreePredicate { pname = name; };
  };
in

builtins.foldl' (set: overlay: set // overlay set set) base overlays
