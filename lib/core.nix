{
  lib,
  address,
  types,
}:

let
  inherit (types) validate;

  # Many functions here take an `address`, which hides the module of that
  # name, so what it offers is brought into scope under the same names.
  inherit (address) local show show-trail;

  /**
    Definitions are told apart by their address and by where they were
    written. Two facts that happen to share a name stay separate.

    Two positions are used. One is that of the attribute a module exports
    the definition under, which every definition in a file has, even one
    that holds nothing. The other is that of a field of the definition,
    which tells apart definitions a helper exports under one attribute.
    Either may be missing for code that does not come from a file, so the
    address is always part of it.

    # Type

    ```
    identify :: Address -> [Position | Null] -> String
    ```
  */
  identify =
    address: positions:
    let
      # The root's name is left out: it identifies nothing.
      name =
        lib.optionalString (address.namespace != null) "${toString address.namespace}:"
        + show (address // { root = null; });
    in
    lib.concatStrings (
      [ name ]
      ++ map (position: "@${position.file}:${toString position.line}:${toString position.column}") (
        lib.filter (position: position != null) positions
      )
    );

  /**
    A definition is a record, or a function from input to a record.

    # Type

    ```
    apply :: (a -> b | b) -> a -> b
    ```
  */
  apply = definition: input: if lib.isFunction definition then definition input else definition;

  /**
    What a definition declares: its types, scopes, and what it uses.

    Declarations are read by calling the definition with an input that throws
    when used, so a declaration can never depend on input.

    # Type

    ```
    declarations :: String -> Definition -> AttrSet
    ```
  */
  declarations =
    name: definition:
    let
      formals = lib.functionArgs definition;
      unusable = what: throw "rhizome: `${name}`: ${what} cannot be used in a declaration";
    in
    apply definition (
      if formals == { } then unusable "input" else lib.mapAttrs (field: _: unusable "`${field}`") formals
    );

  /**
    What a definition declares must be a record. A bare list of members is
    the likely mistake.

    # Type

    ```
    record :: String -> String -> Any -> AttrSet
    ```
  */
  record =
    where: what: value:
    if lib.isAttrs value then
      value
    else
      throw "rhizome: ${where}: a ${what} is a record, got a ${builtins.typeOf value}. ${
        if what == "component" then
          "What it provides goes in `provides`"
        else
          "Its members go in `includes`"
      }";

  /**
    Reject misspelled or leftover fields instead of ignoring them.

    # Type

    ```
    known :: String -> [String] -> AttrSet -> Bool
    ```
  */
  known =
    where: allowed: record:
    let
      unknown = lib.filter (field: !lib.elem field allowed) (lib.attrNames record);
    in
    if unknown == [ ] then
      true
    else
      throw "rhizome: ${where}: unknown field `${lib.head unknown}`; expected one of: ${toString allowed}";

  /**
    A definition that has no name yet. A module's builder returns one, and
    the module names it after the attribute it is exported under. `origin`
    is the module whose builder made it, or null for an instance, which is made
    from a scope.

    Until then it can be passed around but not used. Reaching one through
    `rec` or a `let`, where a file should go through `self`, is the usual
    way to end up holding one. Using it never throws by itself, because a
    throw would be swallowed while a component is probed for what it provides.
    Each place a definition lands checks with `named`, and says so there.

    # Type

    ```
    pending :: Origin | Null -> String -> Definition -> (Address -> Position | Null -> Node) -> Pending
    ```
  */
  pending =
    origin: what: definition: build:
    let
      stated = what == "fact" || what == "collection";
    in
    lib.fix (
      self:
      {
        kind = "pending";
        # Read while a component is probed, before `named` can object.
        id = "pending";
        inherit origin what build;
        source = written definition;
        __functor = _: _: self;
      }
      // lib.optionalAttrs (what == "scope") {
        instance = instanceOf self;
      }
      // lib.optionalAttrs stated (
        {
          # Reading a type needs no name.
          type = types.from (definition.type or types.any);
        }
        // emits self lib.id
      )
    );

  /**
    What makes a fact or collection something to call: with a value, or
    through `each` with any number of them, it makes an emission. `check`
    is applied to each value when the payload is read.

    The list given to `each` may depend on what a component uses, where the
    emissions themselves may not.

    # Type

    ```
    emits :: Fact -> (Any -> Any) -> { __functor :: Any -> Any -> Emission, each :: [Any] -> Emission }
    ```
  */
  emits =
    fact: check:
    let
      emission = each: value: {
        __emission = true;
        inherit fact each value;
      };
    in
    {
      __functor = _: value: emission false (check value);
      each = values: emission true (map check values);
    };

  /**
    Where a definition was written, as `file:line`, or null when it cannot
    be told: it did not come from a file, or it needs its input to say.

    # Type

    ```
    written :: Definition -> String | Null
    ```
  */
  written =
    definition:
    let
      found = builtins.tryEval (
        let
          record = if lib.isFunction definition then definition (throw "input") else definition;

          positions = lib.filter (position: position != null) (
            map (attribute: lib.unsafeGetAttrPos attribute record) (lib.attrNames record)
          );

          first = lib.foldl' (a: b: if b.line < a.line then b else a) (lib.head positions) positions;
        in
        if lib.isAttrs record && positions != [ ] then "${first.file}:${toString first.line}" else null
      );
    in
    if found.success then found.value else null;

  /**
    Pass a definition through, or throw when it has no name yet.

    # Type

    ```
    named :: String -> a -> a
    ```
  */
  named =
    where: value:
    if lib.isAttrs value && (value.kind or null) == "pending" then
      throw "${where}: this ${value.what} has no name${
        lib.optionalString (value.source != null) " (written at ${value.source})"
      }. Reach a file's own definitions through `self`, not `rec` or `let`"
    else
      value;

  /**
    A module: definitions that live at one path. It hands over the
    builders, and names what is exported after the attribute and the path:

        dns = rhizome.module { name = "lab"; root = ./.; path = ./services/dns.nix; } (define: self: {
          record = define.fact { … };                            # lab:services.dns.record
          unit = define.component { provides = [ (self.record "…") ]; };
        });

    - `define`: the builders `scope`, `fact`, `collection`, `derived`, `component`
      and `group`. There are no others, so nothing is defined outside a module.
    - `self`: what the module exports, named.

    `rhizome.load` does this for every file, so files never call it.

    Two attributes are not definitions and pass through untouched: `lib`
    for functions and `vars` for constants. Anything else is rejected,
    including a definition from some other module.

    - `name`: what the root is called in errors and graphs. Two roots may
      share a name and stay apart, though nobody reading could tell them
      apart.
    - `root`: the directory the module belongs to. It is the namespace, so
      the same file under another root is another definition.
    - `path`: the module's file, under `root`. Names start with where it
      sits: `services/dns.nix` and `services/dns/default.nix` are both
      `services.dns`.

    `root` and `path` are paths, and neither has to exist. Together with
    the attribute they are what a definition is.

    Every definition carries its `address`, a `name` rendered from it, and
    the `file` it was written in.

    # Type

    ```
    module :: { name :: String, root :: Path, path :: Path } -> (Builders -> AttrSet -> AttrSet) -> AttrSet
    ```
  */
  module =
    {
      name,
      root,
      path,
    }:
    exports:
    let
      origin = {
        namespace = toString root;
        root =
          if lib.isString name && name != "" then
            name
          else
            throw "rhizome: a module's `name` is what its root is called, a string, got ${
              if lib.isString name then "an empty one" else "a ${builtins.typeOf name}"
            }";
        path = segments root path;
      };

      builder =
        what: build: definition:
        pending origin what definition (address: position: build address position definition);

      builders = {
        scope = builder "scope" nameScope;
        fact = builder "fact" nameFact;
        collection = builder "collection" nameCollection;
        derived = builder "derived" nameDerived;
        component = builder "component" nameComponent;
        group = builder "group" nameGroup;
      };

      self = lib.mapAttrs (
        attribute: value:
        let
          address = origin // {
            name = attribute;
          };

          kind = if lib.isAttrs value then value.kind or null else null;
        in
        if lib.elem attribute reserved then
          value
        else if kind == "pending" && (value.origin == null || value.origin == origin) then
          value.build address (lib.unsafeGetAttrPos attribute exported) // { file = path; }
        else if kind == "pending" then
          throw "rhizome: `${show address}` holds a ${value.what} made with another module's builders"
        # A definition given its input is a use of it, not the definition.
        # It keeps the name it has, so a file may export one.
        else if lib.elem kind kinds && value.applied or false then
          value
        else if lib.elem kind kinds then
          throw "rhizome: `${show address}` holds the ${kind} `${value.name}`, which another module named. A file may export a use of it, given its input, or a group that includes it"
        else
          throw "rhizome: `${show address}` is not a definition. Functions belong in `lib` and constants in `vars`"
      ) exported;

      # An attrset to name, never one definition.
      exported =
        let
          value = exports builders self;
        in
        if !lib.isAttrs value || value ? kind || value ? __emission then
          throw "rhizome: ${toString path} must return an attrset of definitions"
        else
          value;
    in
    self;

  /**
    Where a module sits under its root, as its names spell it:
    `[ "services" "dns" ]` for `services/dns.nix` and for
    `services/dns/default.nix`.

    # Type

    ```
    segments :: Path -> Path -> [String]
    ```
  */
  segments =
    root: path:
    let
      components = lib.path.subpath.components (lib.path.removePrefix root path);
      stem = lib.removeSuffix ".nix" (lib.last components);
    in
    if !lib.isPath root || !lib.isPath path then
      throw "rhizome: a module's `root` and `path` are paths, got a ${builtins.typeOf root} and a ${builtins.typeOf path}"
    else if !lib.path.hasPrefix root path then
      throw "rhizome: the module ${toString path} is not under its root, ${toString root}"
    else if components == [ ] || !lib.hasSuffix ".nix" (lib.last components) then
      throw "rhizome: the module ${toString path} is not a `.nix` file"
    else
      lib.init components ++ lib.optional (stem != "default") stem;

  /**
    A scope's `instance`: a builder for one instance of it.

    # Type

    ```
    instanceOf :: Scope -> Definition -> Pending
    ```
  */
  instanceOf =
    scope: definition:
    pending null "instance" definition (address: _: nameInstance address [ scope ] definition);

  /**
    Attributes of a module that are not definitions.
  */
  reserved = [
    "lib"
    "vars"
  ];

  /**
    What a definition can be.
  */
  kinds = [
    "fact"
    "collection"
    "derived"
    "component"
    "group"
    "scope"
    "instance"
  ];

  /**
    Where a fact or collection with no `scope` lives: the whole evaluation.
    Whoever evaluates the tree reads from here.
  */
  root = {
    kind = "scope";
    address = local "root";
    name = "root";
    id = "root";
  };

  /**
    A kind of place in the tree, such as a datacenter, a host, or a user.

        scope = define.scope { };

    A scope declares nothing. It is something for facts and collections to
    be scoped to, and for instances to be instances of. What sits inside
    what is decided by the tree: a user is inside a host because a user's
    instance is among a host's members, not because either scope says so.
    So a scope's components can be used wherever their facts are provided.

    An instance is one instance of a scope, and is made from it:

        instance = user.scope.instance (input: {
          type.name = t.str;
          label = input.name;
          includes = [ (user.name input.name) ];
        });

    - `includes`: members of its own, alongside the ones it is given.
    - `type`, `label`: as for a component.

    Several instances may implement one scope: a real host and a test double
    are both hosts. Call an instance with its input, then its members:
    `host.instance { name = "nas"; } [ … ]`. A member is a component, a group, an
    instance, a bare emission, or a list of members.

    # Type

    ```
    nameScope :: Address -> Position | Null -> { } -> Scope
    ```
  */
  nameScope =
    address: position: definition:
    let
      name = show address;
    in
    lib.seq (known "scope `${name}`" [ ] definition) (
      lib.fix (self: {
        kind = "scope";
        inherit address name;
        id = identify address [ position ];
        instance = instanceOf self;
      })
    );

  /**
    One value that components state and other components read, without either naming
    the other: a host's name, the editor to build.

        name = define.fact { scope = host.scope; type = t.str; };

        editor = define.fact {
          scope = user.scope;
          type = t.function;
          default = pkgs: pkgs.neovim;
        };

    - `scope` bounds it. What is stated inside one instance of that scope
      reaches the readers inside that instance and nowhere else.
    - `type` checks the value stated.
    - `default` is what readers receive when nothing states it. Without
      one, a fact that is read must be stated. Either way it is stated
      once at most.
    - `allow-unread` lets what is stated go unread. Without it, a value
      nobody reads is an error, so nothing is silently dropped.

    Calling a fact with a value makes an emission. Payloads stay lazy.

    # Type

    ```
    nameFact :: Address -> Position | Null -> { scope? :: Scope, type? :: Type, default? :: Any, allow-unread? :: Bool } -> Fact
    ```
  */
  nameFact =
    address: position: definition:
    stated "fact" address position definition [ "default" ] (self: {
      default =
        if definition ? default then
          { value = validate "fact `${self.name}`: default" self.type definition.default; }
        else
          null;
    });

  /**
    Any number of values, stated by whoever has one: a host's tags, the
    modules that configure it. Readers receive them as a list.

        tag = define.collection { scope = host.scope; type = t.str; };

        module = define.collection {
          scope = host.scope;
          combine = entries: entries;
        };

    - `scope`, `allow-unread`: as for a fact.
    - `type` checks each value stated.
    - `combine` turns what was stated into what readers receive. It is
      given entries, `{ file, value }`, where `file` is the module that
      stated the value: the `path` it was made with. It is null for a
      value stated outside any module, at the top of `eval`. Without
      `combine`, readers receive the values.

    Calling a collection with a value makes an emission. `collection.each`
    takes a list of them, for when how many there are depends on what a
    component uses.

    # Type

    ```
    nameCollection :: Address -> Position | Null -> { scope? :: Scope, type? :: Type, combine? :: [Entry] -> Any, allow-unread? :: Bool } -> Collection
    ```
  */
  nameCollection =
    address: position: definition:
    stated "collection" address position definition [ "combine" ] (_: {
      combine = definition.combine or (map (entry: entry.value));
    });

  /**
    What a fact and a collection share: a scope, a type, and being stated.

    # Type

    ```
    stated :: String -> Address -> Position | Null -> AttrSet -> [String] -> (Node -> AttrSet) -> Node
    ```
  */
  stated =
    kind: address: position: definition: fields: extra:
    let
      name = show address;

      record =
        if lib.isAttrs definition then
          definition
        else
          throw "rhizome: ${kind} `${name}` is a record, got a ${builtins.typeOf definition}";

      self = {
        inherit kind address name;
        id = identify address [
          position
          (
            if record ? scope then
              lib.unsafeGetAttrPos "scope" record
            else if record ? type then
              lib.unsafeGetAttrPos "type" record
            else
              null
          )
        ];
        scope = named "rhizome: ${kind} `${name}`: `scope`" (record.scope or root);
        allow-unread = record.allow-unread or false;
        type = types.from (record.type or types.any);
      }
      // emits self (validate "${kind} `${name}`" self.type)
      // extra self;
    in
    lib.seq (known "${kind} `${name}`" (
      [
        "allow-unread"
        "scope"
        "type"
      ]
      ++ fields
    ) record) self;

  /**
    One value computed from facts, where a fact is stated: a host's
    address worked out from its name and its network, a script writer
    built from the package set.

        domain = define.derived {
          scope = host.scope;
          uses = { inherit (host) name; inherit (datacenter) zone; };
          value = { name, zone }: "${name}.${zone}";
        };

    - `scope` bounds it. It is computed once inside each instance of that
      scope, when something there reads it.
    - `uses`: the facts it reads, each under a local name. Each is scoped
      to its scope or to one around it.
    - `value`: a function from what it uses to the value.

    It is read like a fact, by naming it in `uses`. It is never stated and
    never a member: it is there wherever its scope is. One that nothing
    reads costs nothing and is no error.

    # Type

    ```
    nameDerived :: Address -> Position | Null -> { scope? :: Scope, uses? :: AttrSet, value :: AttrSet -> Any } -> Derived
    ```
  */
  nameDerived =
    address: position: definition:
    let
      name = show address;

      record =
        if lib.isAttrs definition then
          definition
        else
          throw "rhizome: derived `${name}` is a record, got a ${builtins.typeOf definition}";

      self = {
        kind = "derived";
        inherit address name;
        id = identify address [
          position
          (
            if record ? scope then
              lib.unsafeGetAttrPos "scope" record
            else if record ? value then
              lib.unsafeGetAttrPos "value" record
            else
              null
          )
        ];
        scope = named "rhizome: derived `${name}`: `scope`" (record.scope or root);
        uses = record.uses or { };
        value =
          record.value or (throw "rhizome: derived `${name}` needs a `value`: a function from what it uses");

        # Stating one is the mistake to report, and a throw here would be
        # swallowed while a component is probed. So it makes an emission, and
        # `stateable` objects where the emission lands.
        __functor = self: value: {
          __emission = true;
          fact = self;
          each = false;
          inherit value;
        };
      };
    in
    lib.seq (known "derived `${name}`" [
      "scope"
      "uses"
      "value"
    ] record) self;

  /**
    Pass along what an emission states, or throw when it has no name yet
    or is derived, which is computed and never stated.

    # Type

    ```
    stateable :: String -> Fact -> Fact
    ```
  */
  stateable =
    where: fact:
    if (named "rhizome: ${where}: provides" fact).kind == "derived" then
      throw "rhizome: ${where}: provides `${fact.name}`, which is derived. It is computed from what it uses and cannot be stated"
    else
      fact;

  /**
    What a function of a definition's uses is given: every value, or only
    the ones it names.

    # Type

    ```
    pick :: (AttrSet -> a) -> AttrSet -> AttrSet
    ```
  */
  pick =
    function: values:
    let
      formals = lib.functionArgs function;
    in
    if formals == { } then values else lib.intersectAttrs formals values;

  /**
    A derived value inside one instance of its scope: what it reads there,
    and the value. It stands in the tree as a node of that instance, though
    nobody included it.

    # Type

    ```
    derive :: Context -> Derived -> { fact :: Derived, path :: [Step], value :: Any, readers :: [Reader], order :: [Edge], check :: Bool }
    ```
  */
  derive =
    context: fact:
    let
      path = context.path ++ [
        {
          inherit (fact) address kind;
          label = null;
        }
      ];

      where = show-trail path;
      uses = lib.mapAttrs (field: named "rhizome: ${where}: uses `${field}`") fact.uses;
      unknown = lib.filter (name: !(uses ? ${name})) (lib.attrNames (lib.functionArgs fact.value));
    in
    {
      inherit fact path;

      value = fact.value (
        pick fact.value (lib.mapAttrs (_: used: context.pools.${used.scope.id} used) uses)
      );

      readers = map (used: {
        fact = used;
        inherit path where;
      }) (lib.attrValues uses);

      order = map (from: {
        inherit from where;
        to = fact;
      }) (lib.attrValues uses);

      check =
        (lib.isFunction fact.value || throw "rhizome: ${where}: `value` is a function from what it uses")
        && (
          unknown == [ ]
          || throw "rhizome: ${where}: `value` asks for `${lib.head unknown}`, which is not in `uses`"
        )
        && lib.all (outside context where "uses") (lib.attrValues uses);
    };

  /**
    What readers receive, given the entries stated.

    # Type

    ```
    resolve :: Fact | Collection -> [Entry] -> Any
    ```
  */
  resolve =
    fact: entries:
    if fact.kind == "collection" then
      fact.combine entries
    else if entries != [ ] then
      (lib.head entries).value
    else if fact.default != null then
      fact.default.value
    else
      throw "rhizome: nothing provides `${fact.name}`";

  /**
    What a component, a group and an instance share: a definition that may take
    input. Called with it, it is a use of the definition and keeps its name.

    # Type

    ```
    applicable :: String -> Address -> Definition -> Node
    ```
  */
  applicable = kind: address: definition: {
    inherit kind address definition;
    name = show address;
    input = { };
    __functor =
      self: input:
      self
      // {
        inherit input;
        applied = true;
      };
  };

  /**
    A leaf of the tree. It reads facts and states others.

        git = define.component {
          uses = { settings = git.settings; pkgs = host.pkgs; };
          provides = { settings, pkgs }: [ (user.file { … }) (user.package pkgs.git) ];
        };

    - `uses`: the facts it reads, each under a local name.
    - `provides`: its emissions, or a function from what it uses to them.
      Lists may nest, so a helper can return several emissions.
    - `type`, `label`: the type of its input, and a label to tell one use
      of the component from another. The definition is then a function of that
      input: `input: { … }`.

    Which facts a component provides must not depend on what it uses, because
    that is worked out before anything is read. To give a collection a number of
    values that does depend on it, use one emission: `collection.each [ … ]`.

    # Type

    ```
    nameComponent :: Address -> Position | Null -> Definition -> Component
    ```
  */
  nameComponent = address: _: applicable "component" address;

  /**
    Members that belong together, with typed input of their own:

        unit = define.group (input: {
          type.exit-node = t.bool;
          includes = [ (vpn.client input) (secrets.use { … }) ];
        });

    - `includes`: its members.
    - `type`, `label`: as for a component.

    A group reads nothing, so what it holds can never depend on a fact.
    It leaves no trace in the tree: its members belong to the instance the
    group sits in, and one that two groups name is still included once.

    # Type

    ```
    nameGroup :: Address -> Position | Null -> Definition -> Group
    ```
  */
  nameGroup = address: _: applicable "group" address;

  /**
    A branch of the tree: one instance of the scopes it starts. Made with
    `scope.instance`.

    # Type

    ```
    nameInstance :: Address -> [Scope] -> Definition -> Instance
    ```
  */
  nameInstance =
    address: scopes: definition:
    applicable "instance" address definition
    // {
      inherit scopes;
      members = [ ];
      __functor =
        self: input: members:
        if !lib.isAttrs input || !lib.isList members then
          throw "rhizome: `${self.name}` takes its input, then its members: `instance { … } [ … ]`"
        else
          self
          // {
            inherit input members;
            applied = true;
          };
    };

  /**
    Members, with a component or group that several lists name kept once.
    Two profiles may both include a program, and it is still one program.

    Given input, it is the same member when its input is equal too.

    Two components are equal only when they are one definition: each holds
    functions, and a function equals nothing but itself. For the same
    reason, input holding a function makes an instance of its own.

    # Type

    ```
    once :: [Node] -> [Node]
    ```
  */
  once =
    members:
    let
      shared =
        member:
        lib.elem (member.kind or null) [
          "component"
          "group"
        ];

      # Only uses of one definition can be the same member, so each is
      # compared with those and no others. The namespace is part of the
      # key: two projects may each have a definition of one name.
      key = member: identify member.address [ ];

      indexed = lib.imap0 (index: member: { inherit index member; }) members;
      uses = lib.groupBy (use: key use.member) (lib.filter (use: shared use.member) indexed);

      repeated =
        use:
        lib.any (earlier: earlier.index < use.index && earlier.member == use.member) uses.${key use.member};
    in
    map (use: use.member) (lib.filter (use: !shared use.member || !repeated use) indexed);

  /**
    The members of an instance, with every group replaced by what it holds.

    # Type

    ```
    gather :: Context -> [Node | [Node]] -> [Node]
    ```
  */
  gather = context: members: once (expand context members);

  /**
    Members with every group replaced by what it holds, however deep.

    # Type

    ```
    expand :: Context -> [Node | [Node]] -> [Node]
    ```
  */
  expand =
    context: members:
    lib.concatMap (
      member:
      if (member.kind or null) != "group" then
        [ member ]
      else
        let
          group = declare context "group" [ "includes" ] member;
        in
        lib.seq group.check (expand context (group.given.includes or [ ]))
    ) (lib.flatten members);

  /**
    A member that reads a fact and discards it.

    # Type

    ```
    discard :: Fact -> Component
    ```
  */
  discard =
    fact:
    nameComponent (local "discard `${(named "rhizome: `discard`" fact).name}`") null {
      uses.discarded = fact;
    };

  /**
    Whether a fact, or a scope, is among others. Compared by id.

    # Type

    ```
    has :: { id :: String } -> [{ id :: String }] -> Bool
    ```
  */
  has = fact: lib.any (other: other.id == fact.id);

  /**
    Facts with duplicates removed, by id.

    # Type

    ```
    distinct :: [Fact] -> [Fact]
    ```
  */
  distinct = facts: lib.attrValues (lib.listToAttrs (map (c: lib.nameValuePair c.id c) facts));

  /**
    A component, group or instance, read once: where it is, what it declares,
    and its definition given its input.

    - `path`, `where`: the trail to it, which is the one it sits under and
      a step of its own, and that trail as errors spell it.
    - `declared`: its declarations, which cannot depend on input.
    - `given`: the definition, given its input with defaults filled in.
    - `check`: that its input is valid and its fields are known.

    # Type

    ```
    declare :: Context -> String -> [String] -> Node -> { path :: [Step], where :: String, declared :: AttrSet, given :: AttrSet, check :: Bool }
    ```
  */
  declare =
    context: what: fields: node:
    let
      raw = declarations node.name node.definition;
      declared = record where what raw;

      # What a record holds is checked when it is used. An input is
      # written by hand where the node is used, so its fields are checked
      # with the tree. What they hold in turn is still left until used.
      shallow =
        value:
        if lib.isAttrs value then
          lib.all (name: lib.seq value.${name} true) (lib.attrNames value)
        else
          true;

      # An error about the input names the trail, and the trail holds the
      # label, which may read the input. So the label reads an input
      # checked without a trail to name, and everything else reads one
      # that names it.
      quiet = builtins.tryEval (
        let
          input = validate "input" (types.from (raw.type or { })) node.input;
        in
        lib.seq (shallow input) input
      );

      input = validate "${where}: input" (types.from (declared.type or { })) node.input;

      given = apply node.definition input;

      # A label that fails to evaluate must not mask the real error.
      label = builtins.tryEval (
        if quiet.success then (apply node.definition quiet.value).label or null else null
      );

      path = context.path ++ [
        {
          inherit (node) address kind;
          label = if label.success && lib.isString label.value then label.value else null;
        }
      ];

      where = show-trail path;
    in
    {
      inherit
        path
        where
        declared
        given
        ;

      check = lib.seq (shallow input) (
        known where (
          fields
          ++ [
            "type"
            "label"
          ]
        ) declared
      );
    };

  /**
    Whether a fact's scope has been started around here. Throws, naming
    the node, when it has not.

    # Type

    ```
    outside :: Context -> String -> String -> Fact -> Bool
    ```
  */
  outside =
    context: where: verb: fact:
    context.pools ? ${fact.scope.id}
    || throw "rhizome: ${where}: ${verb} `${fact.name}` outside a `${fact.scope.name}` instance";

  /**
    Reject declarations that form a loop: a component that uses A and provides
    into B makes B depend on A. Dependency is tracked per component, so one
    that uses A makes everything it provides depend on A.

    # Type

    ```
    checkOrder :: [{ from :: Fact, to :: Fact, where :: String }] -> Bool
    ```
  */
  checkOrder =
    order:
    let
      edges = lib.attrValues (
        lib.listToAttrs (map (edge: lib.nameValuePair "${edge.from.id} ${edge.to.id}" edge) order)
      );

      # Dropping every edge that nothing leads into, or that leads nowhere,
      # until none can be dropped leaves exactly the edges on a loop.
      prune =
        edges:
        let
          from = lib.listToAttrs (map (edge: lib.nameValuePair edge.from.id null) edges);
          to = lib.listToAttrs (map (edge: lib.nameValuePair edge.to.id null) edges);
        in
        lib.filter (edge: to ? ${edge.from.id} && from ? ${edge.to.id}) edges;

      looping = lib.converge prune edges;
    in
    looping == [ ]
    || throw ''
      rhizome: facts form a cycle:
      ${lib.concatMapStringsSep "\n" (
        edge: "  ${edge.from.name} -> ${edge.to.name}, in ${edge.where}"
      ) looping}
      A component that uses a fact makes everything it provides depend on it. If only part of one does, split it. A derived value depends on everything it uses.'';

  /**
    The entries one emission makes: one, or one per value for `collection.each`.
    How many there are is not known until the payload is read.

    # Type

    ```
    spread :: { path :: [Step], file :: Path | Null } -> Emission -> [{ path :: [Step], file :: Path | Null, value :: Any }]
    ```
  */
  spread =
    writer: emission:
    map (value: writer // { inherit value; }) (
      if emission.each then emission.value else [ emission.value ]
    );

  /**
    A fact takes one statement, so `each` has no place on it. Checking this needs no payload.

    # Type

    ```
    countable :: String -> Emission -> Bool
    ```
  */
  countable =
    where: emission:
    !(emission.each && emission.fact.kind == "fact")
    || throw "rhizome: ${where}: `${emission.fact.name}` is a fact, which holds one value. `each` is for collections";

  /**
    The routes into one reader: one per value of a fact that reaches it.
    Nothing is rendered, so each end is a trail and the fact is its address
    and kind.

    # Type

    ```
    routesTo :: [Step] -> Fact -> [Entry] -> [Route]
    ```
  */
  routesTo =
    to: fact:
    map (entry: {
      fact = { inherit (fact) address kind; };
      from = entry.path;
      inherit to;
    });

  /**
    A bare emission in a member list: written by the instance it sits in.

    # Type

    ```
    evaluateEmission :: Context -> Emission -> Evaluated
    ```
  */
  evaluateEmission =
    context: emission:
    let
      where = show-trail context.path;
      fact = stateable where emission.fact;
    in
    {
      table.${fact.id} = {
        inherit fact;
        entries = spread { inherit (context) path file; } emission;
      };

      readers = [ ];
      order = [ ];
      routes = [ ];
      check = outside context where "provides" fact && countable where emission;
    };

  /**
    A component: what it reads, what it provides, and the checks on both.

    # Type

    ```
    evaluateComponent :: Context -> Component -> Evaluated
    ```
  */
  evaluateComponent =
    context: node:
    let
      this = declare context "component" [ "provides" "uses" ] node;
      inherit (this)
        path
        where
        declared
        given
        ;

      file = node.file or null;
      uses = lib.mapAttrs (field: named "rhizome: ${where}: uses `${field}`") (declared.uses or { });

      provides = given.provides or [ ];

      formals = if lib.isFunction provides then lib.functionArgs provides else { };
      unknown = lib.filter (name: !(uses ? ${name})) (lib.attrNames formals);

      run =
        values: lib.flatten (if lib.isFunction provides then provides (pick provides values) else provides);

      factOf =
        emission: emission.fact or (throw "rhizome: ${where}: `provides` must be a list of emissions");

      # What each local name in `uses` resolves to. Lazy: nothing is resolved
      # until `provides` reads it.
      used = lib.mapAttrs (_: fact: context.pools.${fact.scope.id} fact) uses;

      # Which facts it provides, found without reading anything:
      # it is run with values that throw. That works whenever only the
      # payloads, not the list, depend on what the component uses.
      probe = builtins.tryEval (
        let
          facts = map factOf (run (lib.mapAttrs (_: _: throw "rhizome: read during probe") uses));
        in
        lib.deepSeq (map (c: c.id) facts) facts
      );

      provided = map (stateable where) found;

      found = lib.seq this.check (
        if unknown != [ ] then
          throw "rhizome: ${where}: `provides` asks for `${lib.head unknown}`, which is not in `uses`"
        else if probe.success then
          distinct probe.value
        else
          throw "rhizome: ${where}: which facts it provides depends on what it uses. The list must not: give a collection a varying number of values with `collection.each`"
      );

      emissions = map (emission: emission // { fact = factOf emission; }) (run used);
    in
    {
      # Keyed by fact, so only components that emit into a fact are
      # asked for it, and one whose list depends on a fact never waits on
      # itself.
      table = lib.listToAttrs (
        map (
          fact:
          lib.nameValuePair fact.id {
            inherit fact;
            entries = lib.concatMap (spread { inherit path file; }) (
              lib.filter (emission: emission.fact.id == fact.id) emissions
            );
          }
        ) provided
      );

      readers = map (fact: { inherit fact path where; }) (lib.attrValues uses);

      order = lib.concatMap (from: map (to: { inherit from to where; }) provided) (lib.attrValues uses);
      routes = [ ];

      # Forces every check and each emission's fact, never a payload.
      check =
        this.check
        && lib.all (outside context where "uses") (lib.attrValues uses)
        && lib.all (outside context where "provides") provided
        && lib.all (countable where) emissions;
    };

  /**
    An instance: its members, the pool of what they wrote for the scopes it
    starts, and what passes through to the instances above.

    # Type

    ```
    evaluateInstance :: Context -> Instance -> Evaluated
    ```
  */
  evaluateInstance =
    context: node:
    let
      this = declare context "instance" [ "includes" ] node;
      inherit (this) path where given;

      scopes = map (named "rhizome: ${where}: scope") node.scopes;
      here = scope: has scope scopes;

      inside = {
        inherit path;
        file = node.file or null;
        pools = context.pools // lib.listToAttrs (map (scope: lib.nameValuePair scope.id read) scopes);
      };

      members = map (evaluate inside) (gather inside (node.members ++ (given.includes or [ ])));

      # Whoever combines the entries is given the file each was written in.
      slot = fact: entries: {
        inherit fact entries;
        value = resolve fact (map (entry: { inherit (entry) file value; }) entries);
      };

      # Everything written inside this instance, keyed by fact. Each fact
      # is gathered and resolved once, however many readers it has.
      pool = lib.zipAttrsWith (
        _: tables: slot (lib.head tables).fact (lib.concatMap (table: table.entries) tables)
      ) (map (member: member.table) members);

      # A derived value is written by itself, from where it stands.
      entries =
        fact:
        if derived ? ${fact.id} then
          [ { inherit (derived.${fact.id}) path; } ]
        else
          (pool.${fact.id} or { entries = [ ]; }).entries;

      read =
        fact:
        if fact.kind != "derived" then
          (pool.${fact.id} or (slot fact [ ])).value
        else if derived ? ${fact.id} then
          derived.${fact.id}.value
        else
          # Nothing inside reads it, so nothing has checked it: whoever
          # evaluates the tree is collecting it.
          let
            found = derive inside fact;
          in
          lib.seq found.check found.value;

      # The derived values of this instance that something inside reads,
      # and the ones those read in turn. Each is computed once.
      derived =
        let
          item = fact: {
            key = fact.id;
            inherit fact;
          };

          wanted = facts: map item (lib.filter (fact: fact.kind == "derived" && here fact.scope) facts);
        in
        lib.listToAttrs (
          map (found: lib.nameValuePair found.key (derive inside found.fact)) (
            lib.genericClosure {
              startSet = wanted (map (reader: reader.fact) (lib.concatMap (member: member.readers) members));
              operator =
                found:
                wanted (
                  map (named "rhizome: ${where}: `${found.fact.name}`: uses") (lib.attrValues found.fact.uses)
                );
            }
          )
        );

      allReaders =
        lib.concatMap (member: member.readers) members
        ++ lib.concatMap (found: found.readers) (lib.attrValues derived);
      readers = lib.filter (reader: here reader.fact.scope) allReaders;
      isRead = lib.listToAttrs (map (reader: lib.nameValuePair reader.fact.id true) readers);

      # Values written for nobody are an error, unless the fact says they
      # may go unread. Whoever evaluates the tree reads from the root, so
      # nothing there is unread.
      unread = lib.findFirst (
        slot:
        here slot.fact.scope
        && !slot.fact.allow-unread
        && !(isRead ? ${slot.fact.id})
        && slot.entries != [ ]
      ) null (lib.optionals (!here root) (lib.attrValues pool));

      # A fact holding a single value takes one writer, or one at most.
      miscounted = lib.findFirst (
        reader:
        let
          count = lib.length (entries reader.fact);
        in
        reader.fact.kind == "fact" && (count > 1 || count == 0 && reader.fact.default == null)
      ) null readers;
    in
    {
      inherit pool read;

      # What passes through to the instances above.
      table = lib.filterAttrs (_: slot: !here slot.fact.scope) pool;
      readers = lib.filter (reader: !here reader.fact.scope) allReaders;

      order =
        lib.concatMap (member: member.order) members
        ++ lib.concatMap (found: found.order) (lib.attrValues derived);

      routes =
        lib.concatMap (member: member.routes) members
        ++ lib.concatMap (reader: routesTo reader.path reader.fact (entries reader.fact)) readers;

      check =
        this.check
        && lib.all (member: member.check) members
        && lib.all (found: found.check) (lib.attrValues derived)
        && (
          unread == null
          || throw "rhizome: ${show-trail (lib.head unread.entries).path}: provides `${unread.fact.name}`, which nothing in ${where} uses"
        )
        && (
          miscounted == null
          || throw "rhizome: ${miscounted.where}: uses `${miscounted.fact.name}`, which ${
            let
              found = entries miscounted.fact;
            in
            if found == [ ] then
              "nothing in ${where} provides"
            else
              "is a fact but is stated ${toString (lib.length found)} times in ${where} (by ${
                lib.concatMapStringsSep ", " (entry: show-trail entry.path) found
              })"
          }"
        );
    };

  /**
    One member, whatever kind it is.

    # Type

    ```
    evaluate :: Context -> Node -> Evaluated
    ```
  */
  evaluate =
    context: member:
    let
      node = named "rhizome: ${show-trail context.path}" member;
    in
    if node ? __emission then
      evaluateEmission context node
    else if (node.kind or null) == "instance" then
      evaluateInstance context node
    else if (node.kind or null) == "component" then
      evaluateComponent context node
    else
      throw "rhizome: ${show-trail context.path}: a member must be a component, a group, an instance, or an emission, got ${
        if (node.kind or null) == "derived" then
          "`${node.name}`, which is derived. It is read by naming it in `uses`"
        else if (node.kind or null) != null then
          "a ${node.kind}"
        else
          builtins.typeOf node
      }";

  /**
    Evaluate a tree, or a list of members. The caller stands at the top and
    reads from it: `collect fact` returns what its readers receive.

    The whole tree is checked before anything is returned: inputs,
    declarations, nesting, cycles, that everything used is provided and that
    everything emitted is used. Payloads stay lazy, so a host that is never
    built costs only its structure.

    - `name` is what the top is called in trails and graphs.
    - `scopes` lets the caller stand in for the instances a member would
      normally sit inside, to run it on its own.

    # Type

    ```
    eval :: { name :: String, scopes? :: [Scope] } -> Node | [Node] -> { collect :: Fact -> Any, routes :: [Route] }
    ```
  */
  eval =
    {
      name ? throw "rhizome: `eval` needs a `name`: what the tree is called in errors and graphs",
      scopes ? [ ],
    }:
    tree:
    let
      reachable = [ root ] ++ scopes;
      top = nameInstance (local name) reachable { } { } (lib.toList tree);

      # The trail to whoever evaluates the tree, who reads what reaches the root.
      caller = [
        {
          inherit (top) address kind;
          label = null;
        }
      ];

      result = evaluateInstance {
        path = [ ];
        file = null;
        pools = { };
      } top;

      # The name first: a tree nothing is read from still needs one.
      checked = lib.seq name (lib.seq (checkOrder result.order) result.check);
    in
    lib.seq checked {
      collect =
        fact:
        if !has (named "rhizome: `collect`" fact).scope reachable then
          throw "rhizome: `${fact.name}` is scoped to `${fact.scope.name}` and never reaches the top"
        else
          result.read fact;

      /**
        Who talks to whom: one `{ fact, from, to }` per value that
        reaches a reader. What reaches the root is read by the caller.

        Nothing here is rendered. `fact` is `{ address, kind }`, and
        `from` and `to` are trails: a `{ address, kind, label }` step
        per instance on the way down, then the node. `rhizome.render`
        draws them.
      */
      routes =
        result.routes
        ++ lib.concatMap (slot: routesTo caller slot.fact slot.entries) (
          lib.filter (slot: slot.fact.scope.id == root.id) (lib.attrValues result.pool)
        );
    };
in

{
  inherit
    discard
    eval
    module
    ;
}
