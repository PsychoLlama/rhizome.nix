/**
  Graphviz documents written as Nix data. It knows the dot language and
  nothing about rhizome.

  A graph is `{ name, attrs, defaults, nodes, subgraphs, edges }`, and
  everything but the name may be left out:

  - `attrs`: the graph's own attributes, `{ rankdir = "LR"; }`.
  - `defaults`: attributes for everything of a kind inside it, under
    `graph`, `node` or `edge`.
  - `nodes`: each `{ id, attrs }`.
  - `subgraphs`: each a graph. Graphviz draws one as a box when its name
    starts with `cluster`.
  - `edges`: each `{ from, to, attrs }`, where the ends are node ids.

  Ids and attribute values are any text. They are quoted and escaped here,
  and a newline in one is a line break in a label.
*/
{ lib }:

let
  /**
    Text as a quoted Graphviz string.

    # Type

    ```
    quote :: String | Int -> String
    ```
  */
  quote =
    text:
    let
      escaped = lib.escape [
        ''"''
        "\\"
      ] (toString text);
    in
    ''"${lib.replaceStrings [ "\n" ] [ "\\n" ] escaped}"'';

  /**
    An attribute list, with the space that sets it off: ` [color="red"]`.
    Nothing when there are no attributes.

    # Type

    ```
    list :: { ${name} :: String | Int } -> String
    ```
  */
  list =
    attrs:
    lib.optionalString (attrs != { })
      " [${
         lib.concatStringsSep ", " (lib.mapAttrsToList (name: value: "${name}=${quote value}") attrs)
       }]";

  node =
    {
      id,
      attrs ? { },
    }:
    "${quote id}${list attrs};";

  edge =
    {
      from,
      to,
      attrs ? { },
    }:
    "${quote from} -> ${quote to}${list attrs};";

  # Attributes for every graph, node or edge. A kind with none is left out.
  defaults =
    {
      graph ? { },
      node ? { },
      edge ? { },
    }:
    lib.mapAttrsToList (kind: attrs: "${kind}${list attrs};") (
      lib.filterAttrs (_: attrs: attrs != { }) { inherit graph node edge; }
    );

  /**
    A graph or a subgraph as lines, opened by `keyword`.

    # Type

    ```
    block :: String -> Graph -> [String]
    ```
  */
  block =
    keyword: graph:
    [ "${keyword} ${quote graph.name} {" ]
    ++ map (line: "  ${line}") (
      lib.mapAttrsToList (name: value: "${name}=${quote value};") (graph.attrs or { })
      ++ defaults (graph.defaults or { })
      ++ map node (graph.nodes or [ ])
      ++ lib.concatMap (block "subgraph") (graph.subgraphs or [ ])
      ++ map edge (graph.edges or [ ])
    )
    ++ [ "}" ];

  /**
    A graph with every field checked, so a misspelt one is an error and not
    a part of the picture that silently goes missing.

    # Type

    ```
    check :: Graph -> Graph
    ```
  */
  check =
    graph:
    let
      known = [
        "name"
        "attrs"
        "defaults"
        "nodes"
        "subgraphs"
        "edges"
      ];

      unknown = lib.subtractLists known (lib.attrNames graph);
    in
    if unknown != [ ] then
      throw "rhizome: graphviz: `${graph.name or "?"}`: unknown field `${lib.head unknown}`"
    else
      graph // { subgraphs = map check (graph.subgraphs or [ ]); };
in

{
  /**
    A directed graph as the text of a dot file.

    # Type

    ```
    digraph :: Graph -> String
    ```
  */
  digraph = graph: lib.concatStringsSep "\n" (block "digraph" (check graph) ++ [ "" ]);
}
