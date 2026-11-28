/**
  One line per route: what flows, from which node, to which node.

  # Type

  ```
  text :: [Route] -> [String]
  ```
*/
{ lib, address }:

let
  inherit (address) show-trail;
in

routes:
lib.unique (
  map (route: "${route.fact.name}: ${show-trail route.from} -> ${show-trail route.to}") routes
)
