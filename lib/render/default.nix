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
  text = import ./text.nix { inherit lib address; };
  dot = import ./dot.nix { inherit lib address graph; };
}
