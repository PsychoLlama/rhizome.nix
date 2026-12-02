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
- `nixpkgs.pkgs`: the set. Something inside must read it.
- `nixpkgs.overlays`: a collection of overlays, applied in the order stated.
- `nixpkgs.config.allow-unfree-packages`: a collection of names of unfree packages to allow.
- `nixpkgs.source`, `nixpkgs.host-platform`: facts the instance states. Readable inside it.
- `nixpkgs.options`: a derived value, `{ system, overlays, config }`: what the set is imported with, apart from its source. Build a second set to match with `import other options`, such as another channel.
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
      (flake.evaluation { outputs = tree; })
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

- `flake.output`: a collection of anything a flake returns, such as `{ checks.x86_64-linux.lint = …; }`. Statements merge. Use it for outputs with no collection of their own, such as `lib`.
- `flake.inputs`: a fact holding the flake's `inputs`. State it at the top.
- `flake.overlay`: `overlays`, by name: `(flake.overlay { default = final: prev: { … }; })`.
- `flake.nixos-configuration`: `nixosConfigurations`, by name.
- `flake.darwin-configuration`: `darwinConfigurations`, by name.
- `flake.home-configuration`: `homeConfigurations`, by name.
- `flake.template`: `templates`, by name, each `{ description; path; }`.
- `flake.root`: `rhizome.roots`, by name. See [load](./load.md).
- `flake.evaluation`: `rhizome.evaluations`, by name: what `rhizome.eval` returned, for tools that query or draw the composition. A tree may state itself. See [eval](./eval.md).
- `flake.unit`: reads those seven and states them as `flake.output`. Include it once, at the top.

### Per system

- `flake.per-system.instance { source; system; } [ … ]`: one system of the flake. It is an instance of `nixpkgs.scope` with `system` as its `host-platform`, so everything under [nixpkgs](#nixpkgs) works inside it.
- `flake.per-system.package`: `packages.<system>`, by name: `(flake.per-system.package { hello = pkgs.hello; })`.
- `flake.per-system.dev-shell`: `devShells.<system>`, by name.
- Any other per-system output is stated as `flake.output`, with the system read from `nixpkgs.host-platform`.

### Rules

- An output is stated once. Two statements of `packages.x86_64-linux.hello`, or of one overlay name, are an error naming both files.
- Statements of `flake.output` merge down to the first derivation, typed value such as a NixOS configuration, or value that is not an attrset.
- `flake.lib.combine path` is the `combine` for a by-name collection of your own, bound for `path` in the outputs.
