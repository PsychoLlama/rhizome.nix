/**
  A Graphviz graph. Instances are boxes, nodes are units, and an edge is
  labelled with the facts that flow along it. Single values, such as a
  host's name, are dashed. An instance that writes a value itself appears as a
  node inside its own box.

  `display` says what is printed for each box and on each edge. It is
  given `{ address, label }`: the definition's address, and the label
  telling instances of it apart, or null. Without it the full name is
  printed, `platform.host.instance[nas-001]`. A project can print less,
  since it knows which parts of its names are convention:

      display = { address, label }: lib.last address.path;

  It changes only what is printed. Nodes are still told apart by where
  they are.

  # Type

  ```
  dot :: { display? :: Step -> String } -> [Route] -> String
  ```
*/
{
  lib,
  address,
  graph,
}:

let
  /**
    A string as a quoted Graphviz id.

    # Type

    ```
    quote :: String -> String
    ```
  */
  quote = text: ''"${escape text}"'';

  /**
    A string made safe to sit inside a quoted Graphviz id.

    # Type

    ```
    escape :: String -> String
    ```
  */
  escape = lib.escape [
    ''"''
    "\\"
  ];
in

{
  display ? address.show-step,
}:
routes:
let
  inherit (graph routes) nodes edges;

  # The nodes inside each instance, by its id.
  children = lib.groupBy (node: node.parent) (lib.filter (node: node.parent != null) nodes);

  # The ids of nodes an edge touches. The rest are there only to hold others.
  ends = lib.genAttrs (lib.concatMap (edge: [
    edge.from
    edge.to
  ]) edges) (_: true);

  # What a node or an instance is printed as: its own step, without
  # the instances above it.
  label = node: quote (display (lib.last node.trail));

  box = node: style: "${quote node.id} [label=${label node}${style}];";

  draw = indent: node: if node.instance then cluster indent node else "${indent}${box node ""}";

  cluster =
    indent: node:
    let
      inside = lib.partition (child: child.instance) children.${node.id};
    in
    lib.concatStringsSep "\n" (
      [
        "${indent}subgraph ${quote "cluster ${node.id}"} {"
        "${indent}  label=${label node};"
      ]
      ++ lib.optional (ends ? ${node.id}) "${indent}  ${box node ", shape=plaintext"}"
      ++ map (draw "${indent}  ") (inside.wrong ++ inside.right)
      ++ [ "${indent}}" ]
    );

  arrow =
    edge:
    let
      facts = lib.concatStringsSep "\\n" (
        lib.unique (
          map (
            fact:
            escape (display {
              address = fact;
              label = null;
            })
          ) edge.facts
        )
      );
    in
    "  ${quote edge.from} -> ${quote edge.to} [label=\"${facts}\"${lib.optionalString edge.single ", style=dashed, color=gray50, fontcolor=gray50"}];";
in
lib.concatStringsSep "\n" (
  [
    "digraph rhizome {"
    "  rankdir=LR;"
    "  node [shape=box, style=rounded, fontname=\"sans-serif\"];"
    "  edge [fontname=\"sans-serif\", fontsize=10];"
    "  graph [fontname=\"sans-serif\", style=rounded, color=gray60];"
  ]
  ++ map (draw "  ") (lib.filter (node: node.parent == null) nodes)
  ++ map arrow edges
  ++ [
    "}"
    ""
  ]
)
