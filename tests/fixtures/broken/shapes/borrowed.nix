{ rhizome, ... }:

{
  unit =
    (rhizome.module {
      name = "test";
      root = /test;
      path = /test/elsewhere.nix;
    } (define: _: { unit = define.component { }; })).unit;
}
