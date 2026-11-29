/**
  The Graphviz graph of `dot`, drawn as an SVG by a derivation. It takes
  the same arguments as `dot` and returns a package function, so the
  package set is the caller's:

      packages.graph = pkgs.callPackage (rhizome.render.svg { } result.routes) { };

  `nix build .#graph` then leaves the picture at `result`.

  # Type

  ```
  svg :: { display? :: Step -> String } -> [Route] -> { runCommand, graphviz } -> Derivation
  ```
*/
{ dot }:

options: routes:

{ runCommand, graphviz }:

runCommand "graph.svg"
  {
    nativeBuildInputs = [ graphviz ];
    document = dot options routes;
    passAsFile = [ "document" ];
  }
  ''
    # Graphviz measures text through fontconfig, which wants a cache it
    # can write.
    export XDG_CACHE_HOME="$TMPDIR"

    dot -Tsvg "$documentPath" > "$out"
  ''
