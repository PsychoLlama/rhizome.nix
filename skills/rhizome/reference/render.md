# render

Render the routes of an evaluated tree: who states what for whom.

```nix
packages.graph = pkgs.callPackage rhizome.render.dot {
  inherit (result) routes;
  format = "svg";
};
```

## Functions

- `render.dot { routes; format; display ? …; }`: a package function, for `pkgs.callPackage`. Graphviz draws the picture when it is built. Instances are boxes, units are nodes, and an edge is labelled with what flows along it.
- `format` is any output format of `dot -T`: `svg`, `png`, `pdf`, or `canon` for the Graphviz document itself.
- The caller supplies the package set. Nothing is evaluated from one until the package is built.

## Choosing what is printed

- `display` is a function from `{ address, label }` to the text for a box or an edge. `label` is the instance's label, or null.
- An address is `{ namespace, root, path, name }`: the directory loaded, what its root is called, the file's path as a list, and the attribute.
- Without `display` the full name is printed: `lab:platform.host.instance[web]`. A project can drop what is convention in its own names:

```nix
display = { address, label }: lib.last address.path;
```

- It changes only the text. Nodes are still told apart by where they are.

## Reading the picture

- Facts are drawn dashed and grey; collections solid.
- An instance that states a value itself appears as a node inside its own box.
- Routes between the same two nodes share one edge.

## Usage

- Expose the picture as a package. `nix build .#graph` leaves it at `result`.
- A route is `{ fact, from, to, single }`, where `from` and `to` are lists of `{ address, label }` steps. An address is `{ namespace, path, name }`. Other renderings are ordinary Nix.
