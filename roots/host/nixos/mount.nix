/**
  Where a NixOS machine goes once it is evaluated.
*/
{
  flake,
  root,
  define,
  ...
}:

let
  inherit (root) nixos;
in

{
  /**
    Offers the machine as the flake's `nixosConfigurations.<name>`.
  */
  flake = define.component {
    uses = {
      inherit (root) name;
      inherit (nixos) configuration;
    };

    provides = { name, configuration }: [
      (flake.export.nixos-configurations { ${name} = configuration; })
    ];
  };
}
