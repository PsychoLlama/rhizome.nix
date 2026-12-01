# roots

Roots that ship with rhizome, for what most configurations share. They are the flake's `roots` output, built against its nixpkgs `lib`.

```nix
inherit (inputs.rhizome.roots) flake host nixpkgs;
```

- Use them like any other root: include their components, state their facts, scope your own definitions to their scopes.
- Pass them to `load` so modules can reach them: `rhizome.lib.load { name = "example"; } ./roots/example { inherit lib flake nixpkgs; }`.
- In errors and graphs they are `rhizome/nixpkgs`, `rhizome/flake` and `rhizome/host`, so a root of your own may be called `flake`.

## nixpkgs

One package set, and what shapes it.

- `nixpkgs.scope`: whatever owns one package set, such as a machine or one system of a flake.
- `nixpkgs.instance { source; system; } [ … ]`: builds one set for everything inside. `source` is a path or a flake input.
- `nixpkgs.pkgs`: the set. Something inside must read it.
- `nixpkgs.overlays`: a collection of overlays, applied in the order stated.
- `nixpkgs.config.allow-unfree-packages`: a collection of names of unfree packages to allow.
- `nixpkgs.source`, `nixpkgs.system`: facts the instance states. Readable inside it.
- `nixpkgs.options`: a derived value, `{ system, overlays, config }`: what the set is imported with, apart from its source. Build a second set to match with `import other options`, such as another channel.
- `nixpkgs.unit`: builds the set from those. The instance includes it. Include it directly only in an instance of your own that states `source` and `system`.
- A component that adds an overlay or allows a package cannot also read `pkgs` or `options`: the set would depend on itself.

## host

A machine, as a place to write for. It says nothing about what a machine is given: that is yours to define.

```nix
instance = host.scope.instance (input: {
  label = input.name;
  type.name = host.name.type;

  includes = [
    (host.name input.name)
    self.build
  ];
});

build = define.component {
  uses = {
    name = host.name;
    modules = host.nixos.module;
  };

  provides = { name, modules }: [
    (flake.nixos-configuration { ${name} = lib.nixosSystem { inherit modules; }; })
  ];
};
```

- `host.scope`: one machine. There is no `host.instance`: define your own, taking and stating what your machines need.
- Scope your own facts and collections to `host.scope`, such as an address or the machine's keys.
- `host.name`: a fact, what the machine is called. Stated only where something reads it.
- `host.nixos.module`: a collection of NixOS modules for the machine: `(host.nixos.module { services.openssh.enable = true; })`.
- Read it as a list of modules, each naming the file of the component that stated it, so the module system's errors do too.
- Something on the machine must read it. A module stated on a machine that builds no NixOS is an error.
- A component written against `host.scope` works in any composition that has machines, whatever else they are given.

## flake

A flake's outputs, stated by components. The flake evaluates one tree and returns `collect flake.output`.

```nix
outputs = inputs:
  let
    inherit (inputs.rhizome.roots) flake;

    example = inputs.rhizome.lib.load { name = "example"; } ./roots/example {
      inherit (inputs.nixpkgs) lib;
      inherit (inputs.rhizome.roots) flake nixpkgs;
    };

    tree = inputs.rhizome.lib.eval { name = "outputs"; } [
      (flake.inputs inputs)
      (flake.root { inherit example; })
      flake.unit

      (map (
        system:
        flake.per-system.instance {
          source = inputs.nixpkgs;
          inherit system;
        } [ example.packages.unit ]
      ) [ "x86_64-linux" "aarch64-darwin" ])
    ];
  in
  tree.collect flake.output;
```

### Anywhere

- `flake.output`: a collection of anything a flake returns, such as `{ checks.x86_64-linux.lint = …; }`. Statements merge. Use it for outputs with no collection of their own, such as `homeConfigurations`.
- `flake.inputs`: a fact holding the flake's `inputs`. State it at the top.
- `flake.overlay`: `overlays`, by name: `(flake.overlay { default = final: prev: { … }; })`.
- `flake.nixos-configuration`: `nixosConfigurations`, by name.
- `flake.template`: `templates`, by name, each `{ description; path; }`.
- `flake.root`: `rhizome.roots`, by name. See [load](./load.md).
- `flake.unit`: reads those four and states them as `flake.output`. Include it once, at the top.

### Per system

- `flake.per-system.instance { source; system; } [ … ]`: one system of the flake. It is an instance of `nixpkgs.scope`, so everything under [nixpkgs](#nixpkgs) works inside it.
- `flake.per-system.package`: `packages.<system>`, by name: `(flake.per-system.package { hello = pkgs.hello; })`.
- `flake.per-system.dev-shell`: `devShells.<system>`, by name.
- Any other per-system output is stated as `flake.output`, with the system read from `nixpkgs.system`.

### Rules

- An output is stated once. Two statements of `packages.x86_64-linux.hello`, or of one overlay name, are an error naming both files.
- Statements of `flake.output` merge down to the first derivation, typed value such as a NixOS configuration, or value that is not an attrset.
- `flake.lib.combine path` is the `combine` for a by-name collection of your own, bound for `path` in the outputs.
