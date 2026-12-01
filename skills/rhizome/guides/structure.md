# Structure

What belongs where. Rhizome enforces little of this; it is what keeps a tree readable as it grows.

## A module

- One concern per module: a program, a service, a role, a machine.
- What a consumer includes is always `unit`. Whether that is one component or a group is the file's business.
- Including a component is what turns it on. There is no `enable`.
- What another file needs that is not a fact or collection goes in `vars` or `lib`: `postgres.vars.port`, `backup.lib.schedule`.
- A helper that has to read a fact is a derived value, not a `lib` function that is handed one.
- A script, secret or config file sits beside the component that uses it.

## Facts and collections

- One belongs to the file that reads it. A component wanting a port opened adds to `firewall.port`; the firewall does not know who added.
- One that several files read belongs to none of them. Keep those together with the scopes.
- Prefer a collection to a module option declared so that another component can set it.

## Groups

- A group that adds something of its own names that part and includes it: `unit = define.group { includes = [ self.main plugins.unit ]; };`.
- A profile is a group and holds no logic of its own.
- Two groups may include the same component. It is included once.

## Layout

- One directory for each root, loaded with [load](../reference/load.md), so a file's path is its name. Keep them together: `roots/lab`, `roots/hosts`.
- Group by what a thing is: scopes and what is shared together, then programs, services, roles, and the trees that say what exists.
- The trees are files too: a machine is `unit = host.instance { … } [ … ];` in a file of its own.

## Sharing

- Publish each loaded attrset as a flake output under `rhizome.roots`, named after its directory. Other flakes compose from it the same way local files do.
- A module is easy to take alone when it reads little that other modules own.
- A scope declares nothing about where it sits, so a component travels to any tree that provides the facts it reads. Publishing the scopes and their instances alongside makes that easy.
- Settings a consumer would want to change should be reachable. See [configuration](./configuration.md).
