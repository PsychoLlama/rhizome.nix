/**
  A machine, whatever runs on it. What is true of one is for whoever
  composes it to say: this root states nothing and has no instance.
*/
{
  types,
  self,
  define,
  ...
}:

let
  t = types;
  host = self;
in

{
  /**
    One machine. Scope a definition here when each machine has its own.
  */
  scope = define.scope { };

  /**
    What the machine is called. Needed only where something reads it.
  */
  name = define.fact {
    scope = host.scope;
    type = t.str;
    allow-unread = true;
  };
}
