/**
  The routes of an evaluated tree as a graph: who is there, and what flows
  between them. It is plain data, with no functions in it, and it is what
  the renderings in `render/` share.

  A node is `{ id, trail, parent, instance }`:

  - `id`: the trail as one string, namespaces included. Edges and parents
    refer to a node by it.
  - `trail`: where the node is, one step per instance on the way down.
  - `parent`: the id of the instance the node is in, or null at the top.
  - `instance`: whether other nodes are inside it.

  An edge is `{ from, to, single, facts }`:

  - `from`, `to`: node ids.
  - `single`: whether one value flows along it, not a collection.
  - `facts`: the address of each fact that flows along it.

  # Type

  ```
  graph :: [Route] -> { nodes :: [Node], edges :: [Edge] }
  ```
*/
{ lib, address }:

let
  # Two trees may each have a `services.dns.unit`, and they are not the
  # same node, so the namespace is part of the id.
  id = lib.concatMapStringsSep " > " (
    step:
    lib.optionalString (step.address.namespace != null) "${toString step.address.namespace}:"
    + address.show-step step
  );
in

routes:

let
  # Every end of a route, and every instance above one.
  trails = lib.concatMap (
    route:
    lib.concatMap (trail: map (count: lib.take count trail) (lib.range 1 (lib.length trail))) [
      route.from
      route.to
    ]
  ) routes;

  parent = trail: if lib.length trail == 1 then null else id (lib.init trail);

  # The ids of nodes that have another inside them.
  instances = lib.genAttrs (lib.filter (id: id != null) (map parent trails)) (_: true);
in

{
  # One node per trail, however many routes touch it.
  nodes = lib.attrValues (
    lib.listToAttrs (
      map (
        trail:
        lib.nameValuePair (id trail) {
          id = id trail;
          inherit trail;
          parent = parent trail;
          instance = instances ? ${id trail};
        }
      ) trails
    )
  );

  # Routes between the same two nodes are one edge.
  edges =
    lib.mapAttrsToList
      (
        _: group:
        let
          inherit (lib.head group) from to single;
        in
        {
          from = id from;
          to = id to;
          inherit single;
          facts = lib.unique (map (route: route.fact.address) group);
        }
      )
      (lib.groupBy (route: "${id route.from}\n${id route.to}\n${lib.boolToString route.single}") routes);
}
