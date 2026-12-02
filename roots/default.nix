{ lib, rhizome }:

/**
  The roots rhizome ships with, each a directory here loaded with
  `rhizome.load`. Later ones build on earlier ones.
*/
rec {
  nixpkgs = rhizome.load { name = "rhizome/nixpkgs"; } ./nixpkgs { inherit lib; };

  flake = rhizome.load { name = "rhizome/flake"; } ./flake { inherit lib nixpkgs; };

  host = rhizome.load { name = "rhizome/host"; } ./host { inherit lib nixpkgs flake; };

  user = rhizome.load { name = "rhizome/user"; } ./user {
    inherit
      lib
      nixpkgs
      flake
      host
      ;
  };
}
