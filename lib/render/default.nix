/**
  Renderings of the routes of an evaluated tree:
  `(rhizome.eval { } tree).routes`.
*/
{ lib, address }:

let
  graph = import ./graph.nix { inherit lib; };
  graphviz = import ./graphviz.nix { inherit lib; };
in

{
  json = import ./json.nix {
    report = import ./report.nix { inherit lib graph; };
  };

  dot = import ./dot.nix {
    inherit address;

    document = import ./document.nix {
      inherit
        lib
        address
        graph
        graphviz
        ;
    };
  };
}
