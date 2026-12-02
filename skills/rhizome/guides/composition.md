# Composition

Shapes that recur when a configuration is built from components.

## What an instance knows

- An instance takes what it knows as typed input and states each as a fact: `includes = [ (host.name input.name) ]`.
- Components inside read those facts and never the instance itself.
- A fact wider than one machine, such as a network, is scoped wider. Nothing copies it down.

## Feeding a module system

- Give the module system a collection typed `t.module`, scoped to whatever owns one evaluation.
- Have it hand out modules that say who wrote them: `combine = map ({ file, value }: lib.setDefaultModuleLocation file value)`. The module system's errors then name the component's file.
- One component reads the collection and hands the modules over.
- Components then state ordinary modules: `(host.nixos.module { services.openssh.enable = true; })`.
- For NixOS that collection ships as `roots.host.nixos.module`, and for Home Manager as `roots.user.home-manager.module`. See [roots](../reference/roots.md).
- A component may add to several such collections. A concern that spans two module systems is still one component.

## Many products

- Each thing the outside world consumes is an unscoped collection, collected separately. See [eval](../reference/eval.md).
- A product that does not read machine configuration never evaluates one.
- Typical products: the modules for each machine, a document for an infrastructure tool, an inventory, a graph.

## Many trees

- A test builds its own small tree from the same components. See [testing](./testing.md).
- A program that can stand alone is built from a tree holding only its components.
- A tree is a value. Several can be evaluated side by side in one flake.

## Offers

- A component that tells others about itself adds to their collections: a firewall port, a metrics endpoint, a backup path.
- Set `allow-unread` when it is fine for nobody to read it.

## Breaking loops

- A component that reads one thing and provides another makes the second depend on the first, for everything it provides.
- When that closes a loop, split the component: one part that only offers, one that only consumes.
- When how many values are stated depends on what was read, state them in one emission with `collection.each`.

## Values that need packages

- The tree is evaluated before any package set exists, so a fact cannot carry a package directly.
- A value that needs one is written where a package set is in scope: inside a module, or as a function of the package set that the reader calls.
- Or the set is a fact. `roots.nixpkgs` builds one per instance and components inside read it. See [roots](../reference/roots.md).
- A helper that needs the set is a derived value scoped to `nixpkgs.scope`. Components read the helper and never pass the set along. See [derived](../concepts/derived.md).

## Derived values

- What several components would each compute from the same facts is computed once, as a derived value they all read.
- A product worked out from several collections is an unscoped one, collected like any other.
- A fact that exists only so one component can state what it computed is a derived value instead.
