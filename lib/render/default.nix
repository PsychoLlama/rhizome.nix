/**
  Renderings of the routes of an evaluated tree:
  `(rhizome.eval { } tree).routes`.
*/
{
  lib,
  address,
  graph,
  graphviz,
}:

{
  dot = import ./dot.nix {
    inherit
      lib
      address
      graph
      graphviz
      ;
  };
}
