{ lib, rhizome, ... }:

let
  inherit (rhizome) render;

  tables = import ./tables.nix {
    inherit lib;
    graph = import ../graph.nix { inherit lib; };
  };

  # What the package function hands the builder, with nothing built.
  package = render.json {
    routes = [ ];
    formats.json = _: { generate = name: value: { inherit name value; }; };
  };
in

{
  # The package set is the caller's, in the shape `callPackage` fills.
  "test json asks for the packages it needs" = {
    expr = lib.functionArgs render.json;
    expected = {
      formats = false;
      routes = false;
    };
  };

  "test json names the file" = {
    expr = package.name;
    expected = "routes.json";
  };

  "test json writes the tables" = {
    expr = package.value;
    expected = tables [ ];
  };
}
