---
name: rhizome
description: Documentation for rhizome.nix, a Nix library that composes configuration from components connected by typed facts and collections. Load when reading or writing code that uses `define.component`, `define.fact`, `define.collection`, `define.derived`, `define.group`, `define.scope`, `scope.instance`, `rhizome.load`, `rhizome.eval` or `rhizome.roots`, when deciding how to structure or configure a component, or when an error starts with `rhizome:`.
---

# Rhizome

- A configuration is a tree of components. A component says what it reads and what it provides; rhizome connects the two and checks the whole tree.
- The library is the flake's `lib` output, conventionally bound as `rhizome`. It needs only nixpkgs' `lib`.
- Read the concepts in order the first time. Reach for a guide when deciding how to shape something, and for the reference when you need a signature.

## Concepts

What the model is made of. Each page gives the fields, the rules, and a short example.

- [Module](./concepts/module.md): a file of definitions. What it receives and returns, how definitions get their names, `self`, `lib` and `vars`.
- [Scope and instance](./concepts/scope.md): `define.scope` and `scope.instance`. How a tree gets its shape, and how one scope can have several kinds of instance.
- [Fact and collection](./concepts/fact.md): `define.fact` for one value, `define.collection` for many. Stating, reading, scoping, and the unread rule.
- [Derived](./concepts/derived.md): `define.derived`. A value computed from facts, read like one and never stated. Shared helpers that need the package set.
- [Component and group](./concepts/component.md): `define.component` and `define.group`. `uses`, `provides`, `includes`, typed input, when two inclusions are one, and how loops arise.

## Reference

The rest of the library, by function.

- [load](./reference/load.md): `rhizome.load`. Which files are loaded and skipped, how `default.nix` is treated, and publishing the result for other flakes.
- [eval](./reference/eval.md): `rhizome.eval`, `collect`, `routes`, `rhizome.discard`. What is checked and when, and what may be collected.
- [types](./reference/types.md): every validator, closed records and defaults, `fact.type`, `from` and `validate`.
- [roots](./reference/roots.md): `roots.nixpkgs`, `roots.flake`, `roots.host` and `roots.user`, the roots that ship with rhizome. Building a package set, stating a flake's outputs from components, and writing modules for a machine or a user on it.
- [render](./reference/render.md): `rhizome.render`. Rendering routes as Graphviz, and choosing what is printed. The routes as a JSON file of tables.

## Guides

How to decide. Read these before designing a component, not after.

- [Structure](./guides/structure.md): what belongs in a module, who owns a fact, groups and profiles, directory layout, and sharing components between flakes.
- [Configuration](./guides/configuration.md): the ways to make a component configurable (typed input, a fact, a collection, a constant) and which to use when.
- [Composition](./guides/composition.md): feeding an existing module system, reading several products from one tree, breaking loops, and values that need a package set.
- [Testing](./guides/testing.md): evaluating a component without the tree it normally lives in, with `scopes` or with stand-in instances.
