/**
  The routes as a JSON file of tables, for tools outside Nix to query. It
  is a package function, so the package set is the caller's:

      packages.routes = pkgs.callPackage rhizome.render.json {
        inherit (result) routes;
      };

  `nix build .#routes` then leaves the file at `result`. Its `$schema`
  names a JSON Schema in the store, which the file keeps alive, so an
  editor can describe each field.

  # Type

  ```
  json :: { formats, routes :: [Route] } -> Derivation
  ```
*/
{ lib, graph }:

let
  tables = import ./tables.nix { inherit lib graph; };
in

{ formats, routes }:

(formats.json { }).generate "routes.json" (tables routes)
