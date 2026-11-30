/**
  Renderings of the routes of an evaluated tree:
  `(rhizome.eval { } tree).routes`.
*/
{ lib, address }:

let
  graph = import ./graph.nix { inherit lib; };
in

{
  dot = import ./dot { inherit lib address graph; };
  json = import ./json { inherit lib graph; };
}
