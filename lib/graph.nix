/**
  The routes of an evaluated tree as a graph: who is there, and what flows
  between them. It is plain data, with no functions in it, and it is what
  the renderings in `render/` share. A node is named by its trail, as data.
  How to spell one is left to whoever prints it.

  A node is `{ trail, instance }`:

  - `trail`: where the node is, one step per instance on the way down. The
    trail without its last step is the instance the node is in.
  - `instance`: whether other nodes are inside it.

  An edge is `{ fact, single, from, to }`, one per route:

  - `fact`: the address of the fact that flows along it.
  - `single`: whether the fact holds one value, not a collection.
  - `from`, `to`: the trails of the nodes at each end.

  # Type

  ```
  graph :: [Route] -> { nodes :: [Node], edges :: [Edge] }
  ```
*/
{ lib }:

routes:

let
  # Trails are compared as data, namespaces and all. The text is only a
  # quick way to find equal ones, and to put an instance before what is
  # inside it. It never leaves this file.
  key = lib.concatMapStrings lib.strings.toJSON;

  # Every end of a route, and every instance above one.
  trails = lib.concatMap (
    route:
    lib.concatMap (trail: map (count: lib.take count trail) (lib.range 1 (lib.length trail))) [
      route.from
      route.to
    ]
  ) routes;

  # Trails that have another below them.
  instances = lib.genAttrs (map (trail: key (lib.init trail)) trails) (_: true);
in

{
  # One node per trail, however many routes touch it.
  nodes = lib.attrValues (
    lib.listToAttrs (
      map (
        trail:
        lib.nameValuePair (key trail) {
          inherit trail;
          instance = instances ? ${key trail};
        }
      ) trails
    )
  );

  edges = map (route: {
    fact = route.fact.address;
    inherit (route) single from to;
  }) routes;
}
