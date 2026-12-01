# Derived

One value computed from facts and collections. Components read it like a fact, and nothing states it.

```nix
domain = define.derived {
  scope = host.scope;
  uses = { inherit (host) name; inherit (datacenter) zone; };
  value = { name, zone }: "${name}.host.${zone}";
};
```

## Fields

- `scope`: what it is scoped to. It is computed once inside each instance of that scope. Without it, once for the whole tree.
- `uses`: the facts, collections and derived values it reads, each under a local name.
- `value`: a function from what it uses to the value. Its arguments must all be names in `uses`.

## Using one

- Name it in a component's `uses`, or in another derived value's.
- Nobody includes it. It is there wherever its scope is, and reading it is what computes it.
- One that is unscoped can be collected after `eval`. See [eval](../reference/eval.md).
- The value may be a function: a helper that needs the package set, shared by every component that reads it.

```nix
json = define.derived {
  scope = nixpkgs.scope;
  uses = { inherit (nixpkgs) pkgs; };
  value = { pkgs }: (pkgs.formats.json { }).generate;
};
```

## Rules

- It cannot be stated or included. Either is an error naming it.
- It has no `type` and no `default`. Its value is computed, not given, so there is nothing to check.
- What it uses is scoped to its own scope or to one around it. A value for each host cannot read what belongs to one user.
- What it uses has been read, so the unread rule is satisfied. One that nothing reads is no error and costs nothing.
- It depends on everything it uses. A component that reads it and states something it uses forms a loop, reported like any other.

## When to use one

- A value several components would each work out from the same facts.
- A helper that needs a fact, where a function in `lib` would have every caller pass it in.
- Not for a pure function or a constant. Those are `lib` and `vars`. See [module](./module.md).
- Not for what needs a module system's `config`. That stays inside the module.
