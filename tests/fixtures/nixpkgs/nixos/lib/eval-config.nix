/**
  Stands in for NixOS: a configuration that is only what it was
  evaluated with.
*/
{ system, modules }:

{
  _type = "configuration";
  inherit system modules;
}
