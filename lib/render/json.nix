/**
  The report of the routes as a JSON file. It is a package function, so
  the package set is the caller's:

      packages.report = pkgs.callPackage rhizome.render.json {
        inherit (result) routes;
      };

  `nix build .#report` then leaves the file at `result`. Its `$schema`
  names a JSON Schema in the store, which the file keeps alive, so an
  editor can describe each field.

  # Type

  ```
  json :: { formats, routes :: [Route] } -> Derivation
  ```
*/
{ report }:

{ formats, routes }:

(formats.json { }).generate "report.json" (report routes)
