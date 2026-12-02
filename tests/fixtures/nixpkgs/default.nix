/**
  Stands in for `<nixpkgs>`: a package set that is only what it was
  imported with, after its overlays.
*/
{
  localSystem,
  crossSystem ? localSystem,
  overlays,
  config,
}:

let
  base = {
    inherit config;
    system = crossSystem;
    stdenv.buildPlatform.system = localSystem;
    stdenv.hostPlatform.system = crossSystem;
  };
in

builtins.foldl' (set: overlay: set // overlay set set) base overlays
