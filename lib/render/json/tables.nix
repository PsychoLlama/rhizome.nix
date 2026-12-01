/**
  The routes of an evaluated tree as tables of plain data, for tools
  outside Nix to query. Each thing is stated once and referred to by
  its `id`, which is its index in its table. Nothing in it is rendered: no
  value is a name spelled out of others.

  - `$schema`: the JSON Schema beside this file, which describes the rest.
  - `roots`: `{ id, name, directory }`. The directories definitions were
    loaded from, and what each is called.
  - `definitions`: `{ id, root, kind, path, name }`. Everything that
    appears in a route. `root` is null for what belongs to no root, such
    as the tree itself.
  - `nodes`: `{ id, parent, definition, label }`. The uses of components and
    instances the routes touch, the derived values, and the instances
    above them. The one
    without a parent is the tree, and a parent comes before what is in it.
  - `routes`: `{ fact, from, to }`. One per value that reached a reader:
    a definition and two nodes.

  # Type

  ```
  tables :: [Route] -> AttrSet
  ```
*/
{ lib, graph }:

routes:

let
  /**
    Records as a table: each distinct one once, in the order of its key,
    and the place of any of them in it. The key is text only to compare
    and to sort by. It never leaves this file.

    # Type

    ```
    table :: (a -> String) -> [a] -> { rows :: [a], id :: a -> Int }
    ```
  */
  table =
    text: records:
    let
      rows = lib.attrValues (
        lib.listToAttrs (map (record: lib.nameValuePair (text record) record) records)
      );
      ids = lib.listToAttrs (lib.imap0 (id: record: lib.nameValuePair (text record) id) rows);
    in
    {
      inherit rows;
      id = record: ids.${text record};
    };

  inherit (graph routes) nodes;

  # A step and a route's fact are both a definition in use: its address
  # and its kind.
  definition = used: { inherit (used) address kind; };

  root = address: {
    name = address.root;
    directory = address.namespace;
  };

  rooted = address: address.namespace != null;

  roots = table (
    root:
    lib.strings.toJSON [
      root.directory
      root.name
    ]
  ) (map (definition: root definition.address) (lib.filter (d: rooted d.address) definitions.rows));

  # In the order a reader would look for one: by root, then by where it is.
  definitions = table (
    definition:
    lib.strings.toJSON [
      definition.address.namespace
      definition.address.root
      definition.address.path
      definition.address.name
      definition.kind
    ]
  ) (map (node: definition (lib.last node.trail)) nodes ++ map (route: definition route.fact) routes);

  # One step after another with nothing around them, so a trail's text
  # starts with its parent's and sorts after it.
  trails = table (lib.concatMapStrings lib.strings.toJSON) (map (node: node.trail) nodes);
in

{
  "$schema" = "file://${./routes.schema.json}";

  roots = lib.imap0 (id: root: { inherit id; } // root) roots.rows;

  definitions = lib.imap0 (id: definition: {
    inherit id;
    inherit (definition) kind;
    inherit (definition.address) path name;
    root = if rooted definition.address then roots.id (root definition.address) else null;
  }) definitions.rows;

  nodes = lib.imap0 (id: trail: {
    inherit id;
    parent = if lib.length trail == 1 then null else trails.id (lib.init trail);
    definition = definitions.id (definition (lib.last trail));
    inherit (lib.last trail) label;
  }) trails.rows;

  routes = map (route: {
    fact = definitions.id (definition route.fact);
    from = trails.id route.from;
    to = trails.id route.to;
  }) routes;
}
