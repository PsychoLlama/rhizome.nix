{ lib, rhizome, ... }:

let
  address = import ../address.nix { inherit lib; };

  inherit (rhizome) render;

  trail = map (name: {
    address = address.local name;
    label = null;
  });

  routes = [
    {
      fact = {
        address = address.local "message";
        name = "message";
      };
      from = trail [
        "root"
        "sender"
      ];
      to = trail [
        "root"
        "receiver"
      ];
      single = false;
    }
  ];

  display = { address, ... }: lib.toUpper address.name;

  # What the package function hands the builder, with nothing built.
  package = render.svg {
    inherit routes display;
    runCommand = name: env: script: { inherit name env script; };
    graphviz = "graphviz";
  };
in

{
  # The package set is the caller's, in the shape `callPackage` fills.
  "test svg asks for the packages it needs" = {
    expr = lib.functionArgs render.svg;
    expected = {
      runCommand = false;
      graphviz = false;
      routes = false;
      display = true;
    };
  };

  # `nix build` leaves a file an image viewer opens by its name.
  "test svg names the picture" = {
    expr = package.name;
    expected = "graph.svg";
  };

  # The same document `dot` prints, options included.
  "test svg draws the dot document" = {
    expr = package.env.document;
    expected = render.dot { inherit routes display; };
  };

  "test svg runs graphviz" = {
    expr = package.env.nativeBuildInputs;
    expected = [ "graphviz" ];
  };
}
