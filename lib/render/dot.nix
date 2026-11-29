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
  dot :: { routes :: [Route], display? :: Step -> String } -> String
  ```
*/
{
  lib,
  address,
  graph,
  graphviz,
}:

let
  /**
    A trail as a Graphviz id. Two trees may each have a `services.dns.unit`,
    and they are not the same node, so the namespace is part of it.

    # Type

    ```
    id :: [Step] -> String
    ```
  */
  id = lib.concatMapStringsSep " > " (
    step:
    lib.optionalString (step.address.namespace != null) "${toString step.address.namespace}:"
    + address.show-step step
  );
in

{
  routes,
  display ? address.show-step,
}:
let
  inherit (graph routes) edges;

  nodes = map (node: node // { id = id node.trail; }) (graph routes).nodes;

  # The nodes inside each instance, by its id. Those at the top are under
  # the id of the empty trail.
  children = lib.groupBy (node: id (lib.init node.trail)) nodes;

  # The ids of nodes an edge touches. The rest are there only to hold others.
  ends = lib.genAttrs (lib.concatMap (edge: [
    (id edge.from)
    (id edge.to)
  ]) edges) (_: true);

  # What a node or an instance is printed as: its own step, without
  # the instances above it.
  label = node: display (lib.last node.trail);

  box = attrs: node: {
    inherit (node) id;
    attrs = {
      label = label node;
    }
    // attrs;
  };

  # What is drawn inside an instance, or at the top: a node for each unit
  # and a cluster for each instance.
  inside =
    parent:
    let
      found = lib.partition (node: node.instance) (children.${parent} or [ ]);
    in
    {
      nodes = map (box { }) found.wrong;
      subgraphs = map cluster found.right;
    };

  cluster =
    node:
    let
      within = inside node.id;
    in
    {
      name = "cluster ${node.id}";
      attrs.label = label node;
      nodes = lib.optional (ends ? ${node.id}) (box { shape = "plaintext"; } node) ++ within.nodes;
      inherit (within) subgraphs;
    };

  # Routes between the same two nodes are drawn as one edge.
  arrow =
    group:
    let
      inherit (lib.head group) from to single;
    in
    {
      from = id from;
      to = id to;

      attrs = {
        label = lib.concatStringsSep "\n" (
          lib.unique (
            map (
              edge:
              display {
                address = edge.fact;
                label = null;
              }
            ) group
          )
        );
      }
      // lib.optionalAttrs single {
        style = "dashed";
        color = "gray50";
        fontcolor = "gray50";
      };
    };
in
graphviz.digraph (
  inside (id [ ])
  // {
    name = "rhizome";

    attrs = {
      rankdir = "LR";

      # Graphviz ranks each cluster on its own unless told otherwise, and
      # that fails outright ("trouble in init_rank") on some graphs where
      # edges cross between clusters in both directions.
      newrank = "true";
    };

    defaults = {
      node = {
        shape = "box";
        style = "rounded";
        fontname = "sans-serif";
      };

      edge = {
        fontname = "sans-serif";
        fontsize = 10;
      };

      graph = {
        fontname = "sans-serif";
        style = "rounded";
        color = "gray60";
      };
    };

    edges = map arrow (
      lib.attrValues (
        lib.groupBy (edge: "${id edge.from}\n${id edge.to}\n${lib.boolToString edge.single}") edges
      )
    );
  }
)
