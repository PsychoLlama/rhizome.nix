# eval

Check a tree and read what reached the top.

```nix
result = rhizome.eval { name = "lab"; } tree;

result.collect files.file
```

## Signature

- `rhizome.eval { name; scopes ? [ ]; } tree`: `tree` is a member or a list of members.
- Returns `{ collect, routes }`.

## Options

- `name`: what the tree is called in errors and graphs. Required. It names this composition, not a root: `fleet`, `test`.
- `scopes`: scopes to treat as already started, so components written for them can be evaluated with no instance around them. See [testing](../guides/testing.md).

## Result

- `collect fact`: what readers of an unscoped fact, collection or derived value receive, or of one scoped to one of `scopes`. Collecting anything else is an error.
- `routes`: one record per value that travelled from whoever stated it to a reader. See [render](./render.md).

## Rules

- The whole tree is checked before anything is returned, including the parts nothing reads from: unknown fields, unread values, facts stated twice or not at all, and loops.
- What is unscoped is exempt from the unread check: whoever calls `eval` is its reader.
- Each `collect` is separate. Collecting one does not evaluate the values of another.
- A configuration may evaluate several trees. See [composition](../guides/composition.md).
- A flake publishes each result under `rhizome.evaluations`, named after its tree: `rhizome.evaluations.fleet = result;`. Tools find a composition there to query or draw. See [roots](./roots.md) for stating it from a component.
- Every error starts with `rhizome:` and names where the fault is: `fleet > lab:platform.host.instance[web] > lab:programs.git.unit`. The first step is the tree. Each one after is a definition, as its root's name, a colon, and what follows `root.` in a file.

## Related

- `rhizome.discard fact`: a member that reads a fact or collection and discards it.
