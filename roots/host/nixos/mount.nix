/**
  Where a NixOS machine goes once it is evaluated. `flake` offers it as
  the flake's `nixosConfigurations.<name>`.
*/
{ flake, root, ... }@arguments:

import ../_platform/mount.nix arguments {
  inherit (root.nixos) configuration;
  output = flake.nixos-configuration;
}
