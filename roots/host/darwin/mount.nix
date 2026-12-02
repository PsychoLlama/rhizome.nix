/**
  Where a nix-darwin machine goes once it is evaluated.
*/
{
  flake,
  root,
  define,
  ...
}:

let
  inherit (root) darwin;
in

{
  /**
    Offers the machine as the flake's `darwinConfigurations.<name>`.
  */
  flake = define.component {
    uses = {
      inherit (root) name;
      inherit (darwin) configuration;
    };

    provides = { name, configuration }: [
      (flake.export.darwin-configurations { ${name} = configuration; })
    ];
  };
}
