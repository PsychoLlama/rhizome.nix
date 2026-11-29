{ lib, rhizome }:

/**
  The roots rhizome ships with, each a directory here loaded with
  `rhizome.load`.
*/
{
  nixpkgs = rhizome.load ./nixpkgs { inherit lib; };
}
