/**
  The `config` argument of `import <nixpkgs> { }`.
*/
{
  types,
  root,
  define,
  ...
}:

{
  /**
    Names of unfree packages to allow.
  */
  unfree-packages = define.collection {
    scope = root.scope;
    type = types.str;
  };
}
