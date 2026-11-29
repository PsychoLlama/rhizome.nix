/**
  Renderings of the routes of an evaluated tree:
  `(rhizome.eval { } tree).routes`.
*/
{
  lib,
  address,
  graph,
}:

{
  dot = import ./dot.nix { inherit lib address graph; };
}
