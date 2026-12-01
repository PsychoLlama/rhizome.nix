# render

Render the routes of an evaluated tree: who states what for whom.

```nix
packages.graph = pkgs.callPackage rhizome.render.dot {
  inherit (result) routes;
  format = "svg";
};
```

## Functions

- `render.dot { routes; format; display ? …; }`: a package function, for `pkgs.callPackage`. Graphviz draws the picture when it is built. Instances are boxes, components are nodes, and an edge is labelled with what flows along it.
- `format` is any output format of `dot -T`: `svg`, `png`, `pdf`, or `canon` for the Graphviz document itself.
- `render.json { routes; }`: a package function too. It writes the routes as a JSON file of tables, for tools outside Nix.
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

- Facts and derived values are drawn dashed and grey; collections solid.
- A derived value is a node in the instance it was computed in, with an edge in for each thing it uses.
- An instance is a box even with nothing inside it. One that states a value itself appears as a node inside its own box.
- Routes between the same two nodes share one edge.

## The JSON file

```nix
packages.routes = pkgs.callPackage rhizome.render.json {
  inherit (result) routes;
};
```

- Four tables. Each states a thing once, and an `id` is the row's index in its table.
- `roots`: `{ id, name, directory }`. Where definitions were loaded from.
- `definitions`: `{ id, root, kind, path, name }`. `kind` is `fact`, `collection`, `derived`, `component` or `instance`. `root` is null for what belongs to no root.
- `nodes`: `{ id, parent, definition, label }`. Uses of components and instances, and derived values. The tree is the one node with no parent, and a parent comes before what is inside it.
- `routes`: `{ fact, from, to }`. A definition and two nodes, one row per value.
- Nothing in it is rendered. A name is its parts, never text joined from them.
- `$schema` names a JSON Schema in the store that describes every field. The file keeps it alive, so an editor that opens `result` can read it.
- It covers what the routes touch. A component that neither states nor reads anything that arrives is not in it.

```nu
let routes = open --raw result | from json

# How many values each fact carried.
$routes.routes | get fact | uniq --count | join $routes.definitions value id
```

## Usage

- Expose the picture as a package. `nix build .#graph` leaves it at `result`.
- A route is `{ fact, from, to }`. `fact` is `{ address, kind }`, and `from` and `to` are lists of `{ address, kind, label }` steps.
- `kind` is what the definition is: `fact`, `collection` or `derived` for what flows, `component`, `instance` or `derived` for a step.
- Other renderings are ordinary Nix.
