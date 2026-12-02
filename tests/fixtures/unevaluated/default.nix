/**
  Stands in for a `<nixpkgs>` that must not be imported: a test that
  evaluates the package set fails.
*/
_: throw "the package set was evaluated"
