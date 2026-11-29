{ lib }:

let
  types = import ./types.nix { inherit lib; };
  address = import ./address.nix { inherit lib; };
  graph = import ./graph.nix { inherit lib; };
  graphviz = import ./graphviz.nix { inherit lib; };
  render = import ./render {
    inherit
      lib
      address
      graph
      graphviz
      ;
  };
  core = import ./core.nix {
    inherit
      lib
      address
      types
      ;
  };

  /**
    Everything rhizome exports: the definitions in `core.nix`, the `types`
    and `render` namespaces, and `load`.
  */
  rhizome = core // {
    inherit
      types
      render
      ;
    load = import ./load.nix { inherit lib; } rhizome;
  };
in

rhizome
