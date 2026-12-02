# roots

Roots that ship with rhizome, for what most configurations share. They are the flake's `roots` output, built against its nixpkgs `lib`.

```nix
inherit (inputs.rhizome.roots) flake host nixpkgs user;
```

- Use them like any other root: include their components, state their facts, scope your own definitions to their scopes.
- Pass them to `load` so modules can reach them: `rhizome.lib.load { name = "example"; } ./roots/example { inherit lib flake nixpkgs; }`.
- In errors and graphs they are `rhizome/nixpkgs`, `rhizome/flake`, `rhizome/host` and `rhizome/user`, so a root of your own may be called `flake`.

## nixpkgs

One package set, and what shapes it.

- `nixpkgs.scope`: whatever owns one package set, such as a machine or one system of a flake.
- `nixpkgs.instance { source; host-platform; } [ … ]`: builds one set for everything inside. `source` is a path or a flake input, and `host-platform` is what the set is built for, such as `x86_64-linux`.
- It also takes `build-platform`, the platform the set is built on, to cross compile. Left out, the set is built on the platform it is for.
- `nixpkgs.pkgs`: the set. Something inside must read it.
- `nixpkgs.overlays`: a collection of overlays, applied in the order stated.
- `nixpkgs.config.allow-unfree-packages`: a collection of names of unfree packages to allow.
- `nixpkgs.config.allow-unfree-predicates`: a collection of functions from a package to whether it is allowed though unfree. One saying yes is enough.
- `nixpkgs.config.permitted-insecure-packages`: a collection of insecure packages to permit, each by name and version, such as `openssl-1.1.1w`.
- `nixpkgs.config.allow-broken`, `allow-unsupported-system`, `cuda-support`, `rocm-support`: facts, switches of `config` that are off unless stated. `(nixpkgs.config.cuda-support true)`.
- `nixpkgs.config.allow-aliases`: the same, and on unless stated.
- `nixpkgs.source`, `nixpkgs.host-platform`, `nixpkgs.build-platform`: facts the instance states. Readable inside it. `build-platform` is null when it was left out.
- `nixpkgs.options`: a derived value, `{ localSystem, overlays, config }`, with `crossSystem` when cross compiling: what the set is imported with, apart from its source. Build a second set to match with `import other options`, such as another channel.
- `nixpkgs.unit`: builds the set from those. The instance includes it. Include it directly only in an instance of your own that states `source` and `host-platform`.
- A component that adds an overlay or allows a package cannot also read `pkgs` or `options`: the set would depend on itself.

## host

A machine, as a place to write for. It says nothing about what a machine is given: that is yours to define.

```nix
instance = host.scope.instance (input: {
  label = input.name;
  type.name = host.name.type;

  includes = [
    (host.name input.name)
    (host.nixos.builder inputs.nixpkgs.lib.nixosSystem)
    host.nixos.mount.flake
  ];
});
```

- `host.scope`: one machine. There is no `host.instance`: define your own, taking and stating what your machines need.
- Scope your own facts and collections to `host.scope`, such as an address or the machine's keys.
- `host.name`: a fact, what the machine is called. Stated only where something reads it.
- A component written against `host.scope` works in any composition that has machines, whatever else they are given.

### NixOS

- `host.nixos.module`: a collection of NixOS modules for the machine: `(host.nixos.module { services.openssh.enable = true; })`.
- Read it as a list of modules, each naming the file of the component that stated it, so the module system's errors do too.
- Something on the machine must read it. A module stated on a machine that builds no NixOS is an error.
- `host.nixos.builder`: a fact, the function that evaluates the machine. State `inputs.nixpkgs.lib.nixosSystem`, from whichever nixpkgs the machine's NixOS should come from.
- `host.nixos.configuration`: a derived value, what the builder returns for the machine's modules. It is given `nixpkgs.pkgs`, so the machine must be inside a `nixpkgs.scope` instance.
- `host.nixos.mount.flake`: offers the configuration as the flake's `nixosConfigurations.<name>`. It reads `host.name`.
- The last three are optional. Read `host.nixos.module` yourself to build the machine another way, such as for a deployment tool that takes modules.

### nix-darwin

The same, for a Mac.

- `host.darwin.module`: a collection of nix-darwin modules for the machine.
- `host.darwin.builder`: a fact, the function that evaluates it. State `inputs.nix-darwin.lib.darwinSystem`.
- `host.darwin.configuration`: a derived value, what the builder returns. It is given `nixpkgs.pkgs`.
- `host.darwin.mount.flake`: offers the configuration as the flake's `darwinConfigurations.<name>`.
- A machine is one or the other by what its instance includes. A component that states a `host.nixos.module` on a Mac is an error: nothing there reads it.
- A concern for both is a component per platform, each stating its own modules.

## user

Someone with an account on a machine. Like `host`, it has no instance: define your own.

```nix
instance = user.scope.instance (input: {
  label = input.name;
  type.name = user.name.type;

  includes = [
    (user.name input.name)
    user.home-manager.mount.nixos
  ];
});
```

- `user.scope`: one person on one machine.
- `user.name`, `user.full-name`, `user.email`: facts. What they log in as, what they are called, and where mail reaches them. Each is stated only where something reads it.

### Home Manager

- `user.home-manager.module`: a collection of Home Manager modules for the user, read like `host.nixos.module`. Something must read it.
- `user.home-manager.mount.nixos`: hands the user's modules to their account on a NixOS machine, as a `host.nixos.module` setting `home-manager.users.<name>`. The user must be inside a `host.scope` instance. It reads `user.name`.
- `user.home-manager.mount.darwin`: the same on a Mac, as a `host.darwin.module`.
- Neither imports Home Manager. State that for the machine: `(host.nixos.module inputs.home-manager.nixosModules.home-manager)`, or `darwinModules.home-manager` on a Mac, with options such as `home-manager.useGlobalPkgs`.
- `user.home-manager.builder`: a fact, the function that evaluates a home apart from any machine. State `inputs.home-manager.lib.homeManagerConfiguration`.
- `user.home-manager.configuration`: a derived value, what the builder returns for the user's modules. It is given `nixpkgs.pkgs`, so the user must be inside a `nixpkgs.scope` instance. What Home Manager must be told, such as `home.username`, is a module of your own.
- `user.home-manager.mount.flake`: offers that as the flake's `homeConfigurations.<name>`, named by `user.name`. Two users of one name are an error.
- Everything but the collection is optional. For a home named `<user>@<host>`, or anything else that runs Home Manager, read `user.home-manager.module` in a component of your own.

## flake

A flake, as components see it: `inputs` to read, and `export` to state what it returns. The flake evaluates one tree and returns `collect flake.outputs`.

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
      (flake.export.rhizome.roots { inherit example; })
      (flake.export.rhizome.evaluations { outputs = tree; })

      (map (
        system:
        flake.per-system.instance {
          source = inputs.nixpkgs;
          inherit system;
        } [ example.packages.unit ]
      ) [ "x86_64-linux" "aarch64-darwin" ])
    ];
  in
  tree.collect flake.outputs;
```

### Reading

- `flake.inputs`: a fact holding the flake's `inputs`. State it at the top.
- `flake.outputs`: a derived value, everything exported, as the attrset a flake returns. Nothing states it and nothing includes it. An output nothing was exported to is left out.

### Exporting

Everything under `flake.export` is a collection to state. Each is one output, stated by name: `(flake.export.overlays { default = final: prev: { … }; })`.

- `flake.export.overlays`: `overlays`.
- `flake.export.templates`: `templates`, each `{ description; path; }`.
- `flake.export.nixos-modules`, `darwin-modules`, `home-modules`: `nixosModules`, `darwinModules` and `homeModules`.
- `flake.export.nixos-configurations`, `darwin-configurations`, `home-configurations`: `nixosConfigurations`, `darwinConfigurations` and `homeConfigurations`.
- `flake.export.rhizome.roots`: `rhizome.roots`, what `rhizome.load` returned. See [load](./load.md).
- `flake.export.rhizome.evaluations`: `rhizome.evaluations`, what `rhizome.eval` returned, for tools that query or draw the composition. A tree may state itself. See [eval](./eval.md).
- `flake.export.library`: `lib`, by name: `(flake.export.library { double = x: x * 2; })`. What is under a name is stated whole.
- `flake.export.outputs`: an output with no collection of its own, such as `formatter`, by name: `{ formatter.x86_64-linux = …; }`. A name is stated once and whole: two statements of one output do not merge. An output several components add to wants a collection of your own.

### In a system

- `flake.per-system.instance { source; system; } [ … ]`: one system of the flake. It is an instance of `nixpkgs.scope` with `system` as its `host-platform`, so everything under [nixpkgs](#nixpkgs) works inside it.
- These are scoped to `nixpkgs.scope`. What is stated lands under the system it was stated in: `(flake.export.packages { hello = pkgs.hello; })` is `packages.<system>.hello`.
- `flake.export.packages`: `packages.<system>`.
- `flake.export.dev-shells`: `devShells.<system>`.
- `flake.export.checks`: `checks.<system>`.
- `flake.export.apps`: `apps.<system>`, each `{ type = "app"; program; meta ? { }; }`.
- `flake.per-system.unit`: reads those and hands them to `flake.outputs`, as `flake.per-system.exported`. The instance includes it. Stating one in a package set that is not a system of the flake, such as a machine's, is an error: nothing there reads it.
- A system has one instance. Two of `x86_64-linux` are an error.
- Naming what a system exports evaluates none of it, so long as the names do not depend on the package set. Write `{ hello = pkgs.hello; }`, not a set filtered by what its packages are.

### Rules

- An output is stated once. Two statements of `packages.x86_64-linux.hello`, or of one overlay name, are an error naming both files.
- `flake.export.outputs` refuses an output that has a collection, naming the file and the collection to use.
- `flake.lib.combine path` is the `combine` for a by-name collection of your own, bound for `path` in the outputs. Have a component read it and state the result as `flake.export.outputs`.
