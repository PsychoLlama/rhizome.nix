/**
  Types are validators. They check a value and never merge it.

  A check looks no deeper than the value itself. What a list, an attrset
  or a record holds is checked when it is used, so a set of packages can
  be typed without evaluating them.
*/
{ lib }:

let
  /**
    A type: a name for error messages, and a check of the value itself,
    never of what it holds. `fill` takes where a value that passed was
    found, and returns it with what it holds checked on use and defaults
    put in. It does nothing unless the type holds others.

    # Type

    ```
    mk :: String -> (Any -> Bool) -> Type
    ```
  */
  mk = name: check: {
    __type = name;
    inherit name check;
    fill = _: lib.id;
  };

  /**
    What a value is, for the "got" half of an error.

    # Type

    ```
    describe :: Any -> String
    ```
  */
  describe = value: if lib.isDerivation value then "a derivation" else "a ${lib.typeOf value}";

  /**
    Why a value does not satisfy a type. A record names the field that
    is unknown or missing instead of describing the whole record.

    # Type

    ```
    explain :: Type -> Any -> String
    ```
  */
  explain =
    type: value:
    if type ? explain then type.explain value else "expected ${type.name}, got ${describe value}";

  # The `rec` below names a type `null`, which hides the value there.
  absent = null;
in

rec {
  any = mk "any" (_: true);
  str = mk "str" lib.isString;
  int = mk "int" lib.isInt;
  bool = mk "bool" lib.isBool;
  # Inside this `rec`, `null` is this type, so the value is told by its kind.
  null = mk "null" (value: lib.typeOf value == "null");
  attrs = mk "attrs" lib.isAttrs;
  function = mk "function" lib.isFunction;

  /**
    Where a file or directory is: a Nix path, a derivation, or a string
    holding an absolute path, such as `"${package}/share/thing"`. Nothing
    is checked on disk.

    # Type

    ```
    path :: Type
    ```
  */
  path = mk "path" (
    value: lib.isPath value || lib.isDerivation value || (lib.isString value && lib.hasPrefix "/" value)
  );

  /**
    A module for NixOS, Home Manager, or any system built on the same
    one: a function, an attrset, or a path to a file holding either.
    What is inside is left to the module system.

    # Type

    ```
    module :: Type
    ```
  */
  module = mk "module" (value: lib.isFunction value || lib.isAttrs value || lib.isPath value);

  /**
    A value of one type or the other: the first that the value itself
    satisfies. What it holds is not looked at to choose, so of two lists,
    or two types of attrset, the first is taken.

    # Type

    ```
    either :: Type | AttrSet -> Type | AttrSet -> Type
    ```
  */
  either =
    a: b:
    let
      first = from a;
      second = from b;
    in
    mk "${first.name} or ${second.name}" (value: first.check value || second.check value)
    // {
      fill =
        context: value: if first.check value then first.fill context value else second.fill context value;
    };

  /**
    A list whose every element is of one type, each checked when it is
    used. A plain attrset of types stands in for a record, and its
    defaults are filled in each element.

    # Type

    ```
    list :: Type | AttrSet -> Type
    ```
  */
  list =
    of:
    let
      type = from of;
    in
    mk "list of ${type.name}" lib.isList
    // {
      fill = context: lib.imap0 (index: validate "${context}: [${toString index}]" type);
    };

  /**
    An attrset whose every value is of one type, each checked when it
    is used. As with `list`, a plain attrset of types stands in for a
    record.

    # Type

    ```
    attrs-of :: Type | AttrSet -> Type
    ```
  */
  attrs-of =
    of:
    let
      type = from of;
    in
    mk "attrs of ${type.name}" lib.isAttrs
    // {
      fill = context: lib.mapAttrs (name: validate "${context}: ${name}" type);
    };

  /**
    A closed record: every declared field must be present, and
    undeclared fields are rejected. A field's value is checked when it is
    used.

    # Type

    ```
    record :: AttrSet -> Type
    ```
  */
  record =
    fields:
    let
      types = lib.mapAttrs (_: from) fields;
      names = lib.attrNames types;
    in
    mk "record { ${toString names} }" (
      value:
      lib.isAttrs value
      && lib.all (name: value ? ${name} || types.${name} ? default) names
      && lib.all (name: types ? ${name}) (lib.attrNames value)
    )
    // {
      explain =
        value:
        let
          unknown = lib.filter (name: !(types ? ${name})) (lib.attrNames value);
          missing = lib.filter (name: !(value ? ${name}) && !(types.${name} ? default)) names;
        in
        if !lib.isAttrs value then
          "expected record { ${toString names} }, got ${describe value}"
        else if unknown != [ ] then
          "unknown field `${lib.head unknown}`; expected one of: ${toString names}"
        else
          "missing field `${lib.head missing}`";

      # Fields left out take their defaults.
      fill =
        context: value:
        lib.mapAttrs (
          name: type:
          if value ? ${name} then validate "${context}: ${name}" type value.${name} else type.default
        ) types;
    };

  /**
    A record field that may be left out, and what it is then.

    # Type

    ```
    default :: Type | AttrSet -> Any -> Type
    ```
  */
  default = type: value: from type // { default = value; };

  /**
    A value that may be null, and a record field that is null when left
    out.

    # Type

    ```
    optional :: Type | AttrSet -> Type
    ```
  */
  optional = type: default (either type null) absent;

  /**
    Lets a plain attrset of types stand in for `record`.

    # Type

    ```
    from :: Type | AttrSet -> Type
    ```
  */
  from = type: if type ? __type then type else record type;

  /**
    The value, with defaults filled in, or an error naming where it was
    found and what was expected. What the value holds is checked when it
    is used, and an error there names the way to it: `rules: [1]: port`.

    # Type

    ```
    validate :: String -> Type -> a -> a
    ```
  */
  validate =
    context: type: value:
    if type.check value then
      type.fill context value
    else
      throw "rhizome: ${context}: ${explain type value}";
}
