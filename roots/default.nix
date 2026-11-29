{ lib, rhizome }:

/**
  The roots rhizome ships with, each a directory here loaded with
  `rhizome.load`. Later ones build on earlier ones.
*/
let
  roots = {
    nixpkgs = rhizome.load ./nixpkgs { inherit lib; };

    flake = rhizome.load ./flake {
      inherit lib;
      inherit (roots) nixpkgs;
    };
  };
in

roots
