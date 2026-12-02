/**
  Where a nix-darwin machine goes once it is evaluated. `flake` offers
  it as the flake's `darwinConfigurations.<name>`.
*/
{ flake, root, ... }@arguments:

import ../_platform/mount.nix arguments {
  inherit (root.darwin) configuration;
  output = flake.darwin-configuration;
}
