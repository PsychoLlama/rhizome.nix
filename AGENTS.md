# Project

- `docs/spec/` says what rhizome is for: the problem, goals and constraints. Read it before changing the model. A change that serves no goal there, or breaks a constraint, needs the spec changed first.
- Rhizome: typed facts and collections for composing Nix configuration.
- Seven kinds of definition: scope, instance, fact, collection, derived, component, group. A file's `define` makes them and `rhizome.module` names them after their attributes.
- `lib/load.nix` loads a directory of modules. A module is a file of definitions.
- `lib/core.nix` defines and evaluates them. `types.nix`, `address.nix` and `render/` are independent of it.
- `lib/render/` is everything that draws routes. Only its `default.nix` is exported, as `rhizome.render`.
- `render/graph.nix` turns routes into nodes and edges, as data. The renderings share it.
- Each rendering has a directory there, and its `default.nix` is a package function, so the package set stays the caller's.
- `render/dot/` is `render.dot`, which has Graphviz draw a picture. `document.nix` turns the graph into a Graphviz document, and `graphviz.nix` prints one from Nix data. The printer knows nothing about rhizome.
- `render/json/` is `render.json`, which writes a JSON file. `tables.nix` turns the graph into tables of plain data.
- `render/json/routes.schema.json` describes that file, by hand. Change it with `tables.nix`. The `json` check validates one against the other.
- `roots/` holds the roots rhizome ships with, one directory each, exported as the flake's `roots` output. `roots/default.nix` loads them. They are consumers of `lib/`, never the reverse.
- Pure evaluation. The only dependency is nixpkgs' `lib`.
- `README.md` is the pitch: what rhizome is and why. No reference material.
- `skills/rhizome/` is the documentation, an agent skill exported as the flake's `skills.rhizome` output: `concepts/`, `reference/` and `guides/`, one page per topic, indexed by `SKILL.md`. Keep it in step with the code.
- Examples there are generic. House style (naming, comments, test layout) stays in this file, not in the skill.

# Testing

- `just check` runs formatting and tests. `nix flake check` runs the tests in the sandbox.
- `just test-unit lib/core.test.nix` runs one file.
- A test file sits beside the file it covers, as `<name>.test.nix`, and is found by its suffix.
- Assert on values and on error text. A bare boolean hides the diff.

# Style

- Clear and boring names over clever ones. `foo.bar` over `fooBar`; `foo-bar` when nesting does not fit.
- Keep the model small. A new entity or field has to earn its place.
- Always prefer `lib` over `builtins`.
- Use `/** ... */` docstrings, placed against the value they document.
- Inline rationale stays a `#` comment.
- Comments say what a reader cannot see in the code. No history.
- An error should be clear on its own. If one needs explaining, fix the message.
- Give a docstring a `# Type` block when the value is a function.
- Errors start with `rhizome:` and name the path of the component at fault.
- A shown address is `<root name>:<path>.<attribute>`. The name is for readers. Identity is the directory.
- In a module, alias `self` to the name other modules see it by. Example: `let dns = self`.
