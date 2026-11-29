{ lib, rhizome }:

/**
  The roots rhizome ships with, each a directory here loaded with
  `rhizome.load`. Later ones build on earlier ones.
*/
let
  roots = {
    nixpkgs = rhizome.load { name = "rhizome/nixpkgs"; } ./nixpkgs { inherit lib; };

    flake = rhizome.load { name = "rhizome/flake"; } ./flake {
      inherit lib;
      inherit (roots) nixpkgs;
    };
  };
in

roots
