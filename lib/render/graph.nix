/**
  The routes of an evaluated tree as a graph: who is there, and what flows
  between them. It is plain data, with no functions in it, and it is what
  the renderings beside it share. A node is named by its trail, as data.
  How to spell one is left to whoever prints it.

  A node is `{ trail }`: where it is, one step per instance on the way
  down. The trail without its last step is the instance the node is in,
  and the last step says what the node is.

  An edge is `{ fact, from, to }`, one per route:

  - `fact`: what flows along it, as `{ address, kind }`.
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
in

{
  # One node per trail, however many routes touch it.
  nodes = lib.attrValues (
    lib.listToAttrs (map (trail: lib.nameValuePair (key trail) { inherit trail; }) trails)
  );

  edges = map (route: { inherit (route) fact from to; }) routes;
}
