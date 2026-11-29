/**
  The Graphviz graph of `dot`, drawn as an SVG by a derivation. It is a
  package function taking what `dot` takes, so the package set is the
  caller's:

      packages.graph = pkgs.callPackage rhizome.render.svg { inherit (result) routes; };

  `nix build .#graph` then leaves the picture at `result`.

  # Type

  ```
  svg :: { runCommand, graphviz, routes :: [Route], display? :: Step -> String } -> Derivation
  ```
*/
{ address, dot }:

{
  runCommand,
  graphviz,
  routes,
  display ? address.show-step,
}:

runCommand "graph.svg"
  {
    nativeBuildInputs = [ graphviz ];
    document = dot { inherit routes display; };
    passAsFile = [ "document" ];
  }
  ''
    # Graphviz measures text through fontconfig, which wants a cache it
    # can write.
    export XDG_CACHE_HOME="$TMPDIR"

    dot -Tsvg "$documentPath" > "$out"
  ''
