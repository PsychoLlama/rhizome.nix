{ lib, rhizome, ... }:

let
  t = rhizome.types;

  check = type: value: (t.from type).check value;

  failure = msg: {
    type = "ThrownError";
    inherit msg;
  };
in

{
  # A path is anything that names a file or directory.
  testPaths = {
    expr = [
      (check t.path ./types.nix)
      (check t.path "/etc/hosts")
      (check t.path {
        type = "derivation";
        outPath = "/nix/store/x";
      })
      (check t.path "relative/file")
      (check t.path { })
    ];

    expected = [
      true
      true
      true
      false
      false
    ];
  };

  testPathsSayWhatTheyGot = {
    expr = t.validate "here" t.path 3;
    expectedError = failure "here: expected path, got a int";
  };

  # A list of modules is not a module: the usual slip.
  testModules = {
    expr = [
      (check t.module { })
      (check t.module ({ pkgs, ... }: { }))
      (check t.module ./types.nix)
      (check t.module [ { } ])
      (check t.module "services.nginx.enable")
    ];

    expected = [
      true
      true
      true
      false
      false
    ];
  };

  testPrimitives = {
    expr = [
      (check t.str "a")
      (check t.str 1)
      (check t.int 1)
      (check t.bool true)
      (check t.function (x: x))
      (check t.any null)
      (check t.null null)
      (check (t.either t.str t.null) 1)
    ];

    expected = [
      true
      false
      true
      true
      true
      true
      true
      false
    ];
  };

  # A check looks at the value itself, never at what it holds.
  testContainers = {
    expr = [
      (check (t.list t.str) [ "a" ])
      (check (t.list t.str) "a")
      (check (t.attrs-of t.int) { a = 1; })
      (check (t.attrs-of t.int) 1)
      (check (t.either t.str t.int) 1)
      (check (t.either t.str t.int) true)
    ];

    expected = [
      true
      false
      true
      false
      true
      false
    ];
  };

  testContainersCheckWhatIsUsed = {
    expr =
      let
        packages = t.validate "here" (t.attrs-of t.str) {
          used = "a";
          unused = throw "evaluated";
          wrong = 1;
        };

        list = t.validate "here" (t.list t.str) [
          "a"
          (throw "evaluated")
        ];

        record =
          t.validate "here"
            (t.from {
              used = t.str;
              unused = t.str;
            })
            {
              used = "a";
              unused = throw "evaluated";
            };
      in
      {
        names = lib.attrNames packages;
        inherit (packages) used;
        length = lib.length list;
        first = lib.head list;
        field = record.used;
      };

    expected = {
      names = [
        "unused"
        "used"
        "wrong"
      ];
      used = "a";
      length = 2;
      first = "a";
      field = "a";
    };
  };

  testContainersFailWhereTheyAreUsed = {
    expr = (t.validate "here" (t.attrs-of t.str) { wrong = 1; }).wrong;
    expectedError = failure "rhizome: here: wrong: expected str, got a int";
  };

  # What a value holds does not choose between two types.
  testEitherTakesTheFirstOfTwoAlike = {
    expr = t.validate "here" (t.either (t.list t.str) (t.list t.int)) [ 1 ];
    expectedError = failure "rhizome: here: .0.: expected str, got a int";
  };

  # A plain attrset of types stands in for a record.
  testRecordsAreClosed = {
    expr = [
      (check { name = t.str; } { name = "a"; })
      (check { name = t.str; } { })
      (check { name = t.str; } {
        name = "a";
        extra = 1;
      })
    ];

    expected = [
      true
      false
      false
    ];
  };

  testDefaultsFillMissingFields = {
    expr = t.validate "here" (t.from {
      name = t.str;
      port = t.default t.int 80;
    }) { name = "web"; };

    expected = {
      name = "web";
      port = 80;
    };
  };

  testEitherFillsDefaults = {
    expr = map (t.validate "here" (t.either { port = t.default t.int 80; } t.str)) [
      { }
      "web"
    ];

    expected = [
      { port = 80; }
      "web"
    ];
  };

  testOptionalIsNullWhenLeftOut = {
    expr = t.validate "here" (t.from {
      name = t.str;
      port = t.optional t.int;
    }) { name = "web"; };

    expected = {
      name = "web";
      port = null;
    };
  };

  testOptionalTakesTheValueOrNull = {
    expr = map (t.validate "here" (t.from { port = t.optional t.int; })) [
      { port = 80; }
      { port = null; }
    ];

    expected = [
      { port = 80; }
      { port = null; }
    ];
  };

  testOptionalStillChecksTheValue = {
    expr = t.validate "here" (t.from { port = t.optional t.int; }) { port = "80"; };
    expectedError = failure "rhizome: here: port: expected int or null, got a string";
  };

  # A plain record stands in, and its own defaults are filled.
  testOptionalTakesAPlainRecord = {
    expr = t.validate "here" (t.from {
      tls = t.optional {
        verify = t.default t.bool true;
      };
    }) { tls = { }; };

    expected.tls.verify = true;
  };

  testValidateNamesWhereAndWhat = {
    expr = t.validate "here" t.str 1;
    expectedError = failure "rhizome: here: expected str, got a int";
  };

  # A record names the field at fault, however deep.
  testRecordErrorsNameAWrongField = {
    expr = t.validate "here" (t.from { point.x = t.int; }) { point.x = "one"; };
    expectedError = failure "rhizome: here: point: x: expected int, got a string";
  };

  testRecordErrorsNameAnUnknownField = {
    expr = t.validate "here" (t.from { x = t.int; }) {
      x = 1;
      y = 2;
    };
    expectedError = failure "rhizome: here: unknown field `y`; expected one of: x";
  };

  testRecordErrorsNameAMissingField = {
    expr = t.validate "here" (t.from {
      x = t.int;
      y = t.default t.int 0;
    }) { };
    expectedError = failure "rhizome: here: missing field `x`";
  };

  # Containers take a plain record, fill its defaults, and point at the
  # element at fault.
  testContainersOfRecordsFillDefaults = {
    expr = t.validate "here" (t.from {
      networks = t.attrs-of {
        cidr = t.str;
        pools = t.default (t.list { start = t.str; }) [ ];
      };
    }) { networks.home.cidr = "10.0.1.1/24"; };

    expected.networks.home = {
      cidr = "10.0.1.1/24";
      pools = [ ];
    };
  };

  testContainerErrorsNameTheElement = {
    expr = t.validate "here" (t.attrs-of (t.list { start = t.str; })) {
      home = [
        { start = "a"; }
        { start = 1; }
      ];
    };

    expectedError = failure "rhizome: here: home: .1.: start: expected str, got a int";
  };
}
