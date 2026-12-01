# Rhizome

A typed graph layer above the Nix module system.

> [!WARNING]
> Code written by AI. Breaking changes and no backwards compatibility.

## Purpose

NixOS modules have the same downsides as bash scripts. They take the entire world as input and do whatever they like.

The downsides grow with the scale of your ambition:

- It's hard to share code between hosts, users, or contexts (nixos, home-manager, nix-darwin).
- Projects don't compose. Using a feature from another repo brings along the universe.
- Dependencies and effects are global. Tracing a change requires searching the codebase.
- Getting data, configs, or packages out means evaluating a whole system.

Rhizome sits above the module system. Components state typed facts and read them, and a tree of instances (hosts, users) decides who sees what.

- Dependencies are explicit. A missing or unread value is an error naming the component.
- Instances nest. Two hosts can configure the same component differently.
- Components are plain values with no global namespace.
- One tree produces many outputs: NixOS/HM/Darwin modules, Prometheus scrape targets, Terraform inputs, etc.

## Example

A laptop, two users, and components configuring `git` and `delta` programs.

```nix
# roots/lab/programs/git.nix
{ lib, types, root, self, define, ... }:

{
  # Other components can add to this. One per user.
  settings = define.collection {
    scope = root.platform.user.scope;
    type = types.attrs;
  };

  unit = define.component {
    uses.settings = self.settings;

    provides = { settings }: [
      (root.platform.home-manager.module {
        programs.git = {
          enable = true;
          settings = lib.mkMerge settings;
        };
      })
    ];
  };
}
```

```nix
# roots/lab/programs/delta.nix
{ root, define, ... }:

{
  # Another component configures git's diff viewer.
  unit = define.component {
    provides = [ (root.programs.git.settings { core.pager = "delta"; }) ];
  };
}
```

```nix
# roots/lab/hosts/laptop.nix
{ root, ... }:

let
  inherit (root.platform) host user;
  inherit (root.programs) git delta;
in

{
  unit = host.instance { name = "laptop"; } [
    (user.instance { name = "gill"; } [ git.unit delta.unit ])
    (user.instance { name = "bates"; } [ git.unit ])
  ];
}
```

Gill gets the pager and Bates doesn't. Give Bates `delta.unit` without `git.unit` and evaluation fails, naming exactly what failed and why.

## The Name

"Rhizome" is named after [a philosophical framework](<https://en.wikipedia.org/wiki/Rhizome_(philosophy)>) that tickled my brain. Loosely, a graph where edges define meaning more than the nodes themselves.
