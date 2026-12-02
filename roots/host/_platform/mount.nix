/**
  Where a platform's machine goes once it is evaluated. A platform's
  `mount.nix` calls this with its own `configuration` and the flake
  collection it is offered through.

  # Type

  ```
  mount :: ModuleArguments -> { configuration :: Derived, output :: Collection } -> AttrSet
  ```
*/
{ root, define, ... }:

{ configuration, output }:

{
  /**
    Offers the machine to the flake, under its name.
  */
  flake = define.component {
    uses = {
      inherit (root) name;
      inherit configuration;
    };

    provides = { name, configuration }: [ (output { ${name} = configuration; }) ];
  };
}
