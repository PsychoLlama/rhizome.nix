{ lib, rhizome, ... }:

let
  address = import ../../address.nix { inherit lib; };

  inherit (rhizome) render;

  document = import ./document.nix {
    inherit lib address;
    graph = import ../graph.nix { inherit lib; };
    graphviz = import ./graphviz.nix { inherit lib; };
  };

  step = kind: name: {
    address = address.local name;
    inherit kind;
    label = null;
  };

  routes = [
    {
      fact = {
        address = address.local "message";
        kind = "collection";
      };
      from = [
        (step "instance" "root")
        (step "component" "sender")
      ];
      to = [
        (step "instance" "root")
        (step "component" "receiver")
      ];
    }
  ];

  display = { address, ... }: lib.toUpper address.name;

  # What the package function hands the builder, with nothing built.
  package = render.dot {
    inherit routes display;
    format = "png";
    runCommand = name: env: script: { inherit name env script; };
    graphviz = "graphviz";
  };
in

{
  # The package set is the caller's, in the shape `callPackage` fills.
  "test dot asks for the packages it needs" = {
    expr = lib.functionArgs render.dot;
    expected = {
      runCommand = false;
      graphviz = false;
      routes = false;
      format = false;
      display = true;
    };
  };

  # `nix build` leaves a file a viewer opens by its name.
  "test dot names the picture after its format" = {
    expr = package.name;
    expected = "graph.png";
  };

  "test dot hands graphviz the format" = {
    expr = package.env.format;
    expected = "png";
  };

  "test dot draws the document, as displayed" = {
    expr = package.env.document;
    expected = document { inherit routes display; };
  };

  "test dot runs graphviz" = {
    expr = package.env.nativeBuildInputs;
    expected = [ "graphviz" ];
  };
}
