{ rhizome, ... }:

{
  # Builders that escaped the module they belong to.
  unit =
    (rhizome.module {
      name = "test";
      root = /test;
      path = /test/elsewhere.nix;
    } (define: _: { lib = define; })).lib.component
      { };
}
