{ types, define, ... }:

rec {
  letter = define.collection {
    type = types.str;
  };

  unit = define.component { provides = [ (letter "dear") ]; };
}
