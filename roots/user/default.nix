/**
  Someone with an account on a machine. What is true of one is for
  whoever composes it to say: this root has no instance, and each fact
  is needed only where something reads it.
*/
{
  types,
  self,
  define,
  ...
}:

let
  t = types;
  user = self;

  fact =
    type:
    define.fact {
      scope = user.scope;
      inherit type;
      allow-unread = true;
    };
in

{
  /**
    One person on one machine. Scope a definition here when each has
    their own.
  */
  scope = define.scope { };

  /**
    What they log in as: `ada`.
  */
  name = fact t.str;

  /**
    What they are called: `Ada Lovelace`.
  */
  full-name = fact t.str;

  /**
    Where mail reaches them, and what attributes their work.
  */
  email = fact t.str;
}
