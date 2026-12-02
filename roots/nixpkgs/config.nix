/**
  The `config` argument of `import <nixpkgs> { }`.
*/
{
  types,
  root,
  define,
  ...
}:

let
  t = types;

  # A switch of `config`: stated at most once, and `default` otherwise.
  flag =
    default:
    define.fact {
      scope = root.scope;
      type = t.bool;
      inherit default;
    };
in

{
  /**
    Names of unfree packages to allow.
  */
  allow-unfree-packages = define.collection {
    scope = root.scope;
    type = t.str;
  };

  /**
    Functions from a package to whether it is allowed though unfree. One
    saying yes is enough.
  */
  allow-unfree-predicates = define.collection {
    scope = root.scope;
    type = t.function;
  };

  /**
    Insecure packages to permit, each by name and version: `openssl-1.1.1w`.
  */
  permitted-insecure-packages = define.collection {
    scope = root.scope;
    type = t.str;
  };

  /**
    Whether packages marked broken are allowed.
  */
  allow-broken = flag false;

  /**
    Whether packages are allowed on platforms they do not support.
  */
  allow-unsupported-system = flag false;

  /**
    Whether the set has the old names of renamed packages.
  */
  allow-aliases = flag true;

  /**
    Whether packages that can use CUDA are built with it.
  */
  cuda-support = flag false;

  /**
    Whether packages that can use ROCm are built with it.
  */
  rocm-support = flag false;
}
