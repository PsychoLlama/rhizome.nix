/**
  Where things are, kept as data so each reader can render it to suit: an
  error, a graph, a page of documentation.

  An address names a definition: `{ namespace, root, path, name }`.

  - `namespace`: the directory it was loaded from, or null. Two projects
    may each have a `services.dns.record`, and they are not the same one.
  - `root`: what its root is called, or null. It is for people: it tells
    the two apart on a page, and identifies nothing.
  - `path`: the module it is in, as a list: `[ "services" "dns" ]`.
  - `name`: what the module calls it.

  A trail names a node in an evaluated tree: one step per instance on the way
  down, then the node. A step is `{ address, kind, label }`. `kind` is what
  the definition is, `component`, `instance` or `derived`, and `label` tells instances of
  one definition apart, or is null.
*/
{ lib }:

let
  /**
    An address as one name: `lab:services.dns.record`. Before the colon
    is the root's name, and after it what you would write after `root.` to
    reach the definition. What belongs to no root is only its name.

    # Type

    ```
    show :: Address -> String
    ```
  */
  show =
    address:
    lib.optionalString (address.root != null) "${address.root}:"
    + lib.concatStringsSep "." (address.path ++ [ address.name ]);

  /**
    One step of a trail: `lab:platform.host.instance[nas-001]`.

    # Type

    ```
    show-step :: Step -> String
    ```
  */
  show-step = step: show step.address + lib.optionalString (step.label != null) "[${step.label}]";
in

{
  inherit show show-step;

  /**
    The address of something that belongs to no module.

    # Type

    ```
    local :: String -> Address
    ```
  */
  local = name: {
    namespace = null;
    root = null;
    path = [ ];
    inherit name;
  };

  /**
    A trail as errors spell it: `fleet > lab:platform.host.instance[nas-001] > lab:services.dns.unit`.

    # Type

    ```
    show-trail :: [Step] -> String
    ```
  */
  show-trail = trail: lib.concatStringsSep " > " (map show-step trail);
}
