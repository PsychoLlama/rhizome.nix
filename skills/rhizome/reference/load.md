# load

Mirror a directory of modules as one attrset: `programs/git.nix` is `lab.programs.git`.

```nix
lab = rhizome.load { name = "lab"; } ./roots/lab { inherit inputs lib; };
```

## Signature

- `rhizome.load { name; } directory args`: returns the attrset, called a root.
- `name` is required. It is what the root is called in errors and graphs: `lab:programs.git.unit`.
- Every file is a function, called with `args` plus `define`, `self`, `root`, `module` and `types`. See [module](../concepts/module.md).

## Rules

- A directory becomes an attrset of its files and directories.
- A directory's `default.nix` holds what belongs to the directory itself. Its attributes sit beside the directory's files, and may not share a name with one.
- `foo.nix` beside a directory `foo` is an error.
- Skipped: names starting with `_`, files ending `.test.nix`, and anything that is not Nix.
- Keep NixOS modules, package expressions and other helpers under `_` names so they are not loaded as rhizome modules.
- References between files are lazy, so two files may refer to each other.
- The directory loaded is part of every definition's identity. The same path in another project is a different definition.
- The name identifies nothing. Two roots under one name stay apart and read alike, so pick one that is clear beside other projects' roots. A project with several can qualify them: `lab/hosts`.

## Publishing

- Expose each loaded attrset as a flake output under `rhizome.roots`, named after its directory: `rhizome.roots.lab = lab;`.
- Another flake can then include any component from it, or state its facts: `inputs.other.rhizome.roots.lab.programs.git.unit`.
- See [structure](../guides/structure.md) for what makes a module easy to take alone.
- Rhizome's own are the exception, at `inputs.rhizome.roots`. See [roots](./roots.md).
