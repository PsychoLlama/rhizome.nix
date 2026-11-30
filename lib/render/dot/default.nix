/**
  A picture of the routes, drawn by Graphviz's `dot` in a derivation. It
  is a package function, so the package set is the caller's:

      packages.graph = pkgs.callPackage rhizome.render.dot {
        inherit (result) routes;
        format = "svg";
      };

  `nix build .#graph` then leaves the picture at `result`.

  `format` is any output format `dot -T` knows: `svg`, `png`, `pdf`, or
  `canon` for the Graphviz document itself.

  `display` says what is printed for each box and on each edge. It is
  given `{ address, label }`: the definition's address, and the label
  telling instances of it apart, or null. Without it the full name is
  printed, `platform.host.instance[nas-001]`. A project can print less,
  since it knows which parts of its names are convention:

      display = { address, label }: lib.last address.path;

  # Type

  ```
  dot :: {
    runCommand, graphviz,
    routes :: [Route],
    format :: String,
    display? :: Step -> String,
  } -> Derivation
  ```
*/
{
  lib,
  address,
  graph,
}:

let
  document = import ./document.nix {
    inherit lib address graph;
    graphviz = import ./graphviz.nix { inherit lib; };
  };
in

{
  runCommand,
  graphviz,
  routes,
  format,
  display ? address.show-step,
}:

runCommand "graph.${format}"
  {
    nativeBuildInputs = [ graphviz ];
    document = document { inherit routes display; };
    passAsFile = [ "document" ];
    inherit format;
  }
  ''
    # Graphviz measures text through fontconfig, which wants a cache it
    # can write.
    export XDG_CACHE_HOME="$TMPDIR"

    dot -T"$format" "$documentPath" > "$out"
  ''
