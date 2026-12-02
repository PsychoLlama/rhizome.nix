/**
  What a flake returns for other users of rhizome, under `rhizome`.
*/
{
  types,
  root,
  define,
  ...
}:

let
  t = types;
  flake = root;

  named =
    name:
    define.collection {
      type = t.attrs-of t.attrs;

      combine = flake.lib.combine [
        "rhizome"
        name
      ];
    };
in

{
  /**
    `rhizome.roots`: what `rhizome.load` returned, for other flakes to
    build on.
  */
  roots = named "roots";

  /**
    `rhizome.evaluations`: what `rhizome.eval` returned, for tools that
    query or draw a composition.
  */
  evaluations = named "evaluations";
}
