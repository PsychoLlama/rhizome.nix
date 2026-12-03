# Module

A module is a file of definitions: a function that returns an attrset of them. `rhizome.load` calls it and names what it returns.

```nix
# roots/lab/programs/git.nix
{ types, root, self, define, ... }:

{
  settings = define.collection { type = types.attrs; };   # programs.git.settings
  unit = define.component { uses.settings = self.settings; };  # programs.git.unit

  vars.port = 9418;
  lib.remote = name: "git@example.com:${name}.git";
}
```

## Arguments

- `define`: the builders. `define.scope`, `define.fact`, `define.collection`, `define.derived`, `define.component`, `define.group`.
- `self`: what this file returns, with its definitions named.
- `root`: the whole root, as `load` returns it. Any file reaches any other through it, and itself too: `root.programs.git` is `self`.
- `module`: where this file is, as `{ namespace, root, path, file }`. `namespace` is the directory loaded, as a string, `root` the root's name, `path` the file's place under it as a list, `[ "programs" "git" ]`, and `file` the file itself.
- `types`: the validators. See [types](../reference/types.md).
- Whatever `load` was given, such as `lib` and `inputs`. The library itself is passed only if `load` is given it.

## Rules

- Every attribute is a definition, named after its root, the file's path and the attribute: `lab:programs.git.settings`. The name is what errors and graphs show.
- Two attributes are not definitions: `lib` holds functions and `vars` holds constants. Anything else is an error.
- Refer to the file's own definitions through `self`. Never `rec` or `let`: what they see has no name yet, and using it is an error saying where it was written.
- A definition is made with the file's own `define`. One made elsewhere is an error.
- A file may export a use of another file's definition, given its input: `unit = host.instance { name = "web"; } [ … ];`. A bare one cannot be re-exported.

## Conventions

- `unit` is the attribute a consumer includes.
- An instance of a scope is exported as `instance`, beside its `scope`.
- Alias `self` to the name other modules see: `let git = self;` in `programs/git.nix`. A definition then reads the same inside its module as outside, `git.settings` everywhere.

## Without a file

- `rhizome.module { name; root; path; } (define: self: { … })` makes a module in place. `name` is what the root is called, `root` the directory it belongs to and `path` its file under that. Both are paths, and neither has to exist. Tests use it.
- Every definition carries the `file` it was written in: the module's `path`.
- `rhizome.locate { name; root; path; }` is where such a module is: the `{ namespace, root, path }` a file is given as `module`.
