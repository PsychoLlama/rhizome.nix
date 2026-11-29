{ lib, rhizome, ... }:

let
  address = import ./address.nix { inherit lib; };

  t = rhizome.types;

  # Tests make things one at a time. Each is a module of one.
  make =
    builder: name: definition:
    (rhizome.module {
      root = /test;
      path = /test/default.nix;
    } (define: _: { ${name} = builder define definition; })).${name};

  scope = make (define: define.scope);
  fact = make (define: define.fact);
  collection = make (define: define.collection);
  unit = make (define: define.unit);
  bundle = make (define: define.group);
  instance = scope: make (_: scope.instance);

  # Builders taken out of their module, to make what nothing will name.
  loose =
    (rhizome.module {
      root = /test;
      path = /test/default.nix;
    } (define: _: { lib = define; })).lib;

  group = scope "group" { };

  seat = scope "seat" { };

  # A single value, written by the instance. Nobody has to read it.
  prefix = fact "prefix" {
    scope = group;
    type = t.str;
    allow-unread = true;
  };

  message = collection "message" {
    scope = group;
    type = t.str;
  };

  reply = collection "reply" {
    scope = group;
    type = t.str;
  };

  # Reaches the root.
  report = collection "report" {
    type = t.list t.str;
  };

  sender = unit "sender" {
    uses = { inherit prefix; };
    provides = { prefix }: [ (message "${prefix}!") ];
  };

  # Says the same thing as `sender`, and is a different unit.
  echo = unit "echo" {
    uses = { inherit prefix; };
    provides = { prefix }: [ (message "${prefix}!") ];
  };

  receiver = unit "receiver" {
    uses.messages = message;
    provides = { messages }: [ (report messages) ];
  };

  # An instance that starts a `group` and writes its prefix.
  team = instance group "team" (input: {
    type.prefix = t.str;
    label = input.prefix;
    includes = [ (prefix input.prefix) ];
  });

  # One line per route: what flows, from which node, to which node.
  flows =
    tree:
    map (
      route: "${route.fact.name}: ${address.show-trail route.from} -> ${address.show-trail route.to}"
    ) (rhizome.eval { } tree).routes;

  reports = tree: (rhizome.eval { } tree).collect report;

  failure = msg: {
    type = "ThrownError";
    inherit msg;
  };
in

{
  testValuesFlowDownAndEmissionsFlowUp = {
    expr = reports (
      team { prefix = "hello"; } [
        sender
        receiver
      ]
    );

    expected = [ [ "hello!" ] ];
  };

  # The caller can stand in for an instance, to run one unit on its own.
  testUnitRunsAlone = {
    expr =
      (rhizome.eval { scopes = [ group ]; } [
        (prefix "yo")
        sender
      ]).collect
        message;

    expected = [ "yo!" ];
  };

  # A bare emission is a member like any other.
  testEmissionsCanBeMembers = {
    expr = reports (
      team { prefix = "hi"; } [
        (message "inline")
        receiver
      ]
    );

    expected = [ [ "inline" ] ];
  };

  testMergeEntriesKeepsProvenance =
    let
      audit = collection "audit" {
        type = t.str;
        combine = entries: entries;
      };
    in
    {
      expr =
        (rhizome.eval { } (team { prefix = "hi"; } [ (unit "auditor" { provides = [ (audit "seen") ]; }) ]))
        .collect
          audit;

      expected = [
        {
          file = /test/default.nix;
          value = "seen";
        }
      ];
    };

  # Facts are told apart by definition, not by name.
  testSameNameIsNotSameFact =
    let
      other = collection "message" {
        scope = group;
        type = t.str;
      };
    in
    {
      expr = reports (
        team { prefix = "hi"; } [
          sender
          receiver
          (unit "elsewhere" {
            uses.messages = other;
            provides = { messages }: [ (report messages) ];
          })
        ]
      );

      expected = [
        [ "hi!" ]
        [ ]
      ];
    };

  # The list of emissions may depend on what a unit uses, as long as
  # it declares which facts they go to.
  testEmissionsCanDependOnWhatIsUsed = {
    expr = reports (
      team { prefix = "hi"; } [
        sender
        echo
        (unit "splitter" {
          uses.messages = message;
          provides = { messages }: [ (report.each (map (text: [ text ]) messages)) ];
        })
      ]
    );

    expected = [
      [ "hi!" ]
      [ "hi!" ]
    ];
  };

  # Every check below runs before `eval` returns anything, including for
  # parts of the tree nothing reads from.

  testUndeclaredDependentEmissionsFail = {
    expr = reports (
      team { prefix = "hi"; } [
        sender
        (unit "splitter" {
          uses.messages = message;
          provides = { messages }: map (text: report [ text ]) messages;
        })
      ]
    );

    expectedError = failure "splitter: which facts it provides depends on what it uses";
  };

  testMissingProviderFails = {
    expr = (rhizome.eval { scopes = [ group ]; } sender).routes;
    expectedError = failure "root > sender: uses `prefix`, which nothing in root provides";
  };

  testTwoProvidersFail = {
    expr = reports (
      team { prefix = "hi"; } [
        (prefix "again")
        sender
        receiver
      ]
    );

    expectedError = failure "sender: uses `prefix`, which is a fact but is stated 2 times in root > team.hi.";
  };

  testEmittingOutsideItsScopeFails = {
    expr = (rhizome.eval { } (unit "loud" { provides = [ (message "hi") ]; })).routes;
    expectedError = failure "root > loud: provides `message` outside a `group` instance";
  };

  testUsingOutsideItsScopeFails = {
    expr = (rhizome.eval { } receiver).routes;
    expectedError = failure "root > receiver: uses `message` outside a `group` instance";
  };

  testUnreadEmissionFails = {
    expr = reports (team { prefix = "hi"; } [ sender ]);
    expectedError = failure "sender: provides `message`, which nothing in root > team.hi. uses";
  };

  # Nobody has to read a fact that allows it.
  testFactsMayAllowGoingUnread = {
    expr = reports (team { prefix = "hi"; } [ ]);
    expected = [ ];
  };

  # Holding one value does not excuse a fact from being read.
  testSingleValuesMustBeReadUnlessAllowed =
    let
      motto = fact "motto" {
        scope = group;
        type = t.str;
      };
    in
    {
      expr = reports (team { prefix = "hi"; } [ (motto "onward") ]);
      expectedError = failure "team.hi.: provides `motto`, which nothing in root > team.hi. uses";
    };

  # Two lists naming one unit include it once.
  testUnitsNamedTwiceAreIncludedOnce =
    let
      morning = [ sender ];
      evening = [
        sender
        receiver
      ];
    in
    {
      expr = reports (
        team { prefix = "hi"; } [
          morning
          evening
        ]
      );

      expected = [ [ "hi!" ] ];
    };

  # Given input, it is the same member when the input is equal too.
  testInstancesDifferByInput =
    let
      shout = unit "shout" (input: {
        type.text = t.str;
        provides = [ (message input.text) ];
      });
    in
    {
      expr = reports (
        team { prefix = "hi"; } [
          (shout { text = "hey"; })
          (shout { text = "hey"; })
          (shout { text = "you"; })
          receiver
        ]
      );

      expected = [
        [
          "hey"
          "you"
        ]
      ];
    };

  # Two projects may each have a unit of one name. Both are kept.
  testUnitsOfOneNameInTwoProjectsAreBothIncluded =
    let
      shout =
        root: text:
        (rhizome.module {
          inherit root;
          path = root + "/default.nix";
        } (define: _: { shout = define.unit { provides = [ (message text) ]; }; })).shout;
    in
    {
      expr = reports (
        team { prefix = "hi"; } [
          (shout /ours "hey")
          (shout /theirs "you")
          receiver
        ]
      );

      expected = [
        [
          "hey"
          "you"
        ]
      ];
    };

  # A group of members is a list, and lists nest.
  testMemberListsNest = {
    expr = reports (
      team { prefix = "hi"; } [
        [
          sender
          [ echo ]
        ]
        receiver
      ]
    );

    expected = [
      [
        "hi!"
        "hi!"
      ]
    ];
  };

  # A helper may return several emissions.
  testConfigListsNest = {
    expr = reports (
      team { prefix = "hi"; } [
        (unit "chatty" {
          provides = [
            (message "one")
            [
              (message "two")
              (message "three")
            ]
          ];
        })
        receiver
      ]
    );

    expected = [
      [
        "one"
        "two"
        "three"
      ]
    ];
  };

  # A single value with a default is the default when nobody states it...
  testDefaultsStandInWhenNothingIsStated =
    let
      motto = fact "motto" {
        scope = group;
        type = t.str;
        default = "none";
      };

      reader = unit "reader" {
        uses = { inherit motto; };
        provides = { motto }: [ (report [ motto ]) ];
      };
    in
    {
      expr = [
        (reports (team { prefix = "hi"; } [ reader ]))
        (reports (
          team { prefix = "hi"; } [
            reader
            (motto "onward")
          ]
        ))
      ];

      expected = [
        [ [ "none" ] ]
        [ [ "onward" ] ]
      ];
    };

  # ...and still takes one statement at most.
  testDefaultsStillRejectTwoStatements =
    let
      motto = fact "motto" {
        scope = group;
        type = t.str;
        default = "none";
      };
    in
    {
      expr = reports (
        team { prefix = "hi"; } [
          (motto "onward")
          (motto "upward")
          (rhizome.discard motto)
        ]
      );

      expectedError = failure "uses `motto`, which is a fact but is stated 2 times in root > team.hi.";
    };

  testMembersMustBeNodes = {
    expr = reports (team { prefix = "hi"; } [ message ]);
    expectedError = failure "root > team.hi.: a member must be a unit, a group, an instance, or an emission, got a collection";
  };

  # A scope declares nothing. What sits inside what is the tree's business.
  testScopesDeclareNothing = {
    expr = (scope "loose" { within = group; }).id;
    expectedError = failure "scope `loose`: unknown field `within`";
  };

  testDefinitionsAreRecords = {
    expr = (fact "bare" (_: { })).id;
    expectedError = failure "fact `bare` is a record, got a lambda";
  };

  # `combine` belongs to a collection, and `default` to a fact.
  testFactsDoNotCombine = {
    expr = (fact "bare" { combine = lib.length; }).id;
    expectedError = failure "fact `bare`: unknown field `combine`";
  };

  testCollectionsHaveNoDefault = {
    expr = (collection "bare" { default = [ ]; }).id;
    expectedError = failure "collection `bare`: unknown field `default`";
  };

  # The type only checks. A default is a value like any other.
  testDefaultsAreTypeChecked = {
    expr =
      (fact "motto" {
        type = t.str;
        default = 42;
      }).default.value;

    expectedError = failure "fact `motto`: default: expected str, got a int";
  };

  # A tool can tell the two apart, and see what a fact falls back to.
  testFactsAndCollectionsAreData = {
    expr =
      let
        made =
          rhizome.module
            {
              root = /test;
              path = /test/default.nix;
            }
            (
              define: _: {
                name = define.fact { };
                motto = define.fact { default = null; };
                tag = define.collection { };
                total = define.collection { combine = lib.length; };
              }
            );
      in
      [
        { inherit (made.name) kind default; }
        { inherit (made.motto) kind default; }
        made.tag.kind
        (made.tag.combine [
          {
            file = /test/default.nix;
            value = 1;
          }
        ])
        (made.total.combine [
          1
          2
        ])
      ];

    expected = [
      {
        kind = "fact";
        default = null;
      }
      {
        kind = "fact";
        default.value = null;
      }
      "collection"
      [ 1 ]
      2
    ];
  };

  testFactsRejectUnknownFields = {
    expr =
      (collection "stale" {
        type = t.str;
        default = "x";
      }).id;

    expectedError = failure "collection `stale`: unknown field `default`";
  };

  # Reading from the root is limited to what reaches it.
  testCollectingAScopedFactFromTheTopFails = {
    expr =
      (rhizome.eval { } (
        team { prefix = "hi"; } [
          sender
          receiver
        ]
      )).collect
        message;

    expectedError = failure "`message` is scoped to `group` and never reaches the top";
  };

  # A cycle is reported with the unit behind each edge.
  testCyclesNameTheUnits = {
    expr = reports (
      team { prefix = "hi"; } [
        (unit "a" {
          uses.messages = message;
          provides = [ (reply "a") ];
        })
        (unit "b" {
          uses.replies = reply;
          provides = [ (message "b") ];
        })
      ]
    );

    expectedError = failure "message -> reply, in root > team.hi. > a";
  };

  # Whoever composes the tree can also discard a fact, explicitly.
  testIgnoreReadsAndDiscards = {
    expr = reports (
      team { prefix = "hi"; } [
        sender
        (rhizome.discard message)
      ]
    );

    expected = [ ];
  };

  # A fact takes one statement.
  testEachIsForCollections = {
    expr = reports (
      team { prefix = "hi"; } [ (unit "eager" { provides = [ (prefix.each [ "a" ]) ]; }) ]
    );
    expectedError = failure "eager: `prefix` is a fact, which holds one value. `each` is for collections";
  };

  # `each` works on a bare emission too, and may be empty.
  testEachCanBeAMember = {
    expr = reports (
      team { prefix = "hi"; } [
        (message.each [
          "one"
          "two"
        ])
        (message.each [ ])
        receiver
      ]
    );

    expected = [
      [
        "one"
        "two"
      ]
    ];
  };

  testEachValueIsTypeChecked = {
    expr = reports (
      team { prefix = "hi"; } [
        (message.each [ 42 ])
        receiver
      ]
    );

    expectedError = failure "collection `message`: expected str, got a int";
  };

  testInstancesTakeInputThenMembers = {
    expr = reports (team [ sender ] [ ]);
    expectedError = failure "`team` takes its input, then its members";
  };

  testConfigCanOnlyAskForWhatIsUsed = {
    expr = reports (
      team { prefix = "hi"; } [
        (unit "greedy" {
          provides = { prefix }: [ ];
        })
      ]
    );

    expectedError = failure "greedy: `provides` asks for `prefix`, which is not in `uses`";
  };

  testUnknownFieldsFail = {
    expr = reports (
      team { prefix = "hi"; } [
        (unit "stale" {
          collects = [ message ];
        })
      ]
    );

    expectedError = failure "stale: unknown field `collects`";
  };

  testInputIsTypeChecked = {
    expr = reports (team { prefix = 1; } [ ]);
    expectedError = failure "root > team: input: prefix: expected str, got a int";
  };

  # A label reads the input the unit sees, defaults included.
  testLabelReadsDefaultedInput =
    let
      shout = unit "shout" (input: {
        type.text = t.default t.str "hey";
        label = input.text;
        provides = [ (report [ input.text ]) ];
      });
    in
    {
      expr = map (route: address.show-trail route.from) (rhizome.eval { } (shout { })).routes;
      expected = [ "root > shout[hey]" ];
    };

  # A label that reads a missing field does not hide that it is missing.
  testLabelDoesNotMaskMissingInput = {
    expr = reports (team { } [ ]);
    expectedError = failure "root > team: input: missing field `prefix`";
  };

  # A field with a default may be left out.
  testInputFieldsCanHaveDefaults =
    let
      greeter = unit "greeter" (input: {
        type = {
          name = t.str;
          greeting = t.default t.str "hello";
        };
        provides = [ (report [ "${input.greeting} ${input.name}" ]) ];
      });
    in
    {
      expr = reports [
        (greeter { name = "ada"; })
        (greeter {
          name = "ada";
          greeting = "hi";
        })
      ];

      expected = [
        [ "hello ada" ]
        [ "hi ada" ]
      ];
    };

  # Definitions made by one helper are told apart by name, so a unit that
  # may appear twice gets a fact per instance.
  testInstancesGetTheirOwnFacts =
    let
      inbox = name: rec {
        letter = collection "${name}.letter" {
          scope = group;
          type = t.str;
        };

        reader = unit name {
          uses.letters = letter;
          provides = { letters }: [ (report letters) ];
        };
      };

      home = inbox "home";
      work = inbox "work";
    in
    {
      expr = reports (
        team { prefix = "hi"; } [
          home.reader
          work.reader
          (home.letter "postcard")
          (work.letter "invoice")
          (work.letter "memo")
        ]
      );

      expected = [
        [ "postcard" ]
        [
          "invoice"
          "memo"
        ]
      ];
    };

  # A declaration must not depend on input.
  testDeclarationsCannotUseInput = {
    expr = reports (
      team { prefix = "hi"; } [
        (unit "dynamic" (input: {
          type.loud = t.bool;
          uses = if input.loud then { messages = message; } else { };
        }) { loud = true; })
      ]
    );

    expectedError = failure "`dynamic`: input cannot be used in a declaration";
  };

  # Payloads are the one thing left lazy: checked when used.
  testEmissionPayloadIsTypeChecked = {
    expr =
      (rhizome.eval { scopes = [ group ]; } (unit "numeric" { provides = [ (message 42) ]; })).collect
        message;

    expectedError = failure "collection `message`: expected str, got a int";
  };

  # Each team bounds `message`: the two do not see each other's.
  testScopesBoundFacts = {
    expr = reports (
      instance (scope "company" { }) "company" { } { } [
        (team { prefix = "hello"; } [
          sender
          receiver
        ])
        (team { prefix = "hola"; } [
          sender
          echo
          receiver
        ])
      ]
    );

    expected = [
      [ "hello!" ]
      [
        "hola!"
        "hola!"
      ]
    ];
  };

  # An instance that does not start the fact's scope is transparent to it.
  testFactsPassThroughOtherInstances = {
    expr = reports (
      team { prefix = "hey"; } [
        (instance seat "subteam" { } { } [ sender ])
        receiver
      ]
    );

    expected = [ [ "hey!" ] ];
  };

  # Nesting is the tree's: a team can sit at a desk as well as hold one.
  testScopesNestHoweverTheTreeSays = {
    expr = reports (
      instance seat "desk" { } { } [
        (team { prefix = "hi"; } [
          sender
          receiver
        ])
      ]
    );
    expected = [ [ "hi!" ] ];
  };

  # Whoever evaluates names the top, for trails and graphs.
  testTheTopCanBeNamed = {
    expr = (rhizome.eval { name = "office"; } [ receiver ]).routes;
    expectedError = failure "office > receiver: uses `message` outside a `group` instance";
  };

  # A second instance for the same scope: a stand-in for `team` that needs
  # no input.
  testSeveralInstancesCanImplementAScope = {
    expr = reports (
      instance group "double" { includes = [ (prefix "test") ]; } { } [
        sender
        receiver
      ]
    );

    expected = [ [ "test!" ] ];
  };

  # A fact's type can be reused, so a record that carries its values
  # changes with it.
  testFactTypesCanBeReferenced =
    let
      summary = fact "summary" {
        type = {
          first = message.type;
          all = t.list message.type;
        };
      };
    in
    {
      expr =
        (rhizome.eval { } (summary {
          first = 1;
          all = [ ];
        })).collect
          summary;

      expectedError = failure "fact `summary`: first: expected str, got a int";
    };

  # One uses messages and emits replies; the other does the reverse.
  testFactCyclesAreRejectedFromDeclarations = {
    expr = reports (
      team { prefix = "hi"; } [
        (unit "a" {
          uses.messages = message;
          provides = [ (reply "a") ];
        })
        (unit "b" {
          uses.replies = reply;
          provides = [ (message "b") ];
        })
      ]
    );

    expectedError = failure "facts form a cycle";
  };

  # A route is data: the fact's address, and a trail for each end.
  testRoutesAreStructured = {
    expr =
      builtins.head
        (rhizome.eval { } (
          team { prefix = "hello"; } [
            sender
            (rhizome.discard message)
          ]
        )).routes;

    expected = {
      fact = {
        inherit (prefix) address;
        name = "prefix";
      };

      single = true;

      from = [
        {
          address = address.local "root";
          label = null;
        }
        {
          inherit (team) address;
          label = "hello";
        }
      ];

      to = [
        {
          address = address.local "root";
          label = null;
        }
        {
          inherit (team) address;
          label = "hello";
        }
        {
          inherit (sender) address;
          label = null;
        }
      ];
    };
  };

  testRoutes = {
    expr = flows (
      team { prefix = "hello"; } [
        sender
        receiver
      ]
    );

    expected = [
      "prefix: root > team[hello] -> root > team[hello] > sender"
      "message: root > team[hello] > sender -> root > team[hello] > receiver"
      "report: root > team[hello] > receiver -> root"
    ];
  };

  # A module names what it exports after the attribute and its own path.
  testModulesNameTheirExports =
    let
      mail =
        rhizome.module
          {
            root = /lab;
            path = /lab/services/mail.nix;
          }
          (
            define: self: {
              floor = define.scope { };
              letter = define.collection { };
              writer = define.unit { provides = [ (self.letter "dear") ]; };
              unit = define.group { includes = [ self.writer ]; };
              office = self.floor.instance { };

              lib.stamp = 1;
              values.price = 2;
            }
          );
    in
    {
      expr = {
        names = map (name: mail.${name}.name) [
          "floor"
          "letter"
          "writer"
          "unit"
          "office"
        ];

        inherit (mail.letter) address file;
        stamp = mail.lib.stamp + mail.values.price;
        letters = (rhizome.eval { } mail.unit).collect mail.letter;
      };

      expected = {
        names = [
          "services.mail.floor"
          "services.mail.letter"
          "services.mail.writer"
          "services.mail.unit"
          "services.mail.office"
        ];

        address = {
          namespace = "/lab";
          path = [
            "services"
            "mail"
          ];
          name = "letter";
        };

        file = /lab/services/mail.nix;

        stamp = 3;
        letters = [ "dear" ];
      };
    };

  # Two projects may use one path. Their definitions stay apart.
  testNamespacesKeepDefinitionsApart =
    let
      letter =
        root:
        (rhizome.module
          {
            inherit root;
            path = root + "/default.nix";
          }
          (
            define: _: {
              letter = define.collection {
                type = t.str;
              };
            }
          )
        ).letter;

      ours = letter /ours;
      theirs = letter /theirs;
    in
    {
      expr =
        (rhizome.eval { } [
          (ours "dear")
          (theirs "hello")
        ]).collect
          ours;

      expected = [ "dear" ];
    };

  # A directory's `default.nix` is named after the directory.
  testModulesAreNamedAfterTheirFile = {
    expr =
      map
        (
          path:
          (rhizome.module {
            root = /lab;
            inherit path;
          } (define: _: { unit = define.unit { }; })).unit.name
        )
        [
          /lab/services/mail.nix
          /lab/services/mail/default.nix
          /lab/default.nix
        ];

    expected = [
      "services.mail.unit"
      "services.mail.unit"
      "unit"
    ];
  };

  testModulesSitUnderTheirRoot = {
    expr =
      (rhizome.module {
        root = /lab;
        path = /elsewhere/mail.nix;
      } (define: _: { unit = define.unit { }; })).unit.name;
    expectedError = failure "rhizome: the module /elsewhere/mail.nix is not under its root, /lab";
  };

  testModulesAreNixFiles = {
    expr =
      (rhizome.module {
        root = /lab;
        path = /lab/mail;
      } (define: _: { unit = define.unit { }; })).unit.name;
    expectedError = failure "rhizome: the module /lab/mail is not a `.nix` file";
  };

  testModulesTakePaths = {
    expr =
      (rhizome.module {
        root = "lab";
        path = [ "mail" ];
      } (define: _: { unit = define.unit { }; })).unit.name;
    expectedError = failure "rhizome: a module's `root` and `path` are paths, got a string and a list";
  };

  # A value stated at the top of `eval` was written in no module.
  testEntriesOutsideAModuleHaveNoFile =
    let
      audit = collection "audit" {
        type = t.str;
        combine = entries: entries;
      };
    in
    {
      expr = (rhizome.eval { } [ (audit "seen") ]).collect audit;

      expected = [
        {
          file = null;
          value = "seen";
        }
      ];
    };

  # `rec` sees a definition before the module has named it.
  testRecReachesUnnamedDefinitions =
    let
      mail =
        rhizome.module
          {
            root = /test;
            path = /test/default.nix;
          }
          (
            define: _: rec {
              letter = define.collection {
                type = t.str;
              };

              unit = define.unit { provides = [ (letter "dear") ]; };
            }
          );
    in
    {
      expr = (rhizome.eval { } mail.unit).collect mail.letter;
      expectedError = failure "rhizome: root > unit: provides: this collection has no name .written at";
    };

  testUnnamedErrorsSayWhatToDo = {
    expr = (rhizome.eval { } (loose.unit { })).routes;
    expectedError = failure "Reach a file's own definitions through `self`, not `rec` or `let`";
  };

  testUnnamedMembersFail = {
    expr = (rhizome.eval { } (loose.unit { })).routes;
    expectedError = failure "rhizome: root: this unit has no name";
  };

  testUnnamedUsesFail = {
    expr =
      (rhizome.eval { } (
        unit "reader" {
          uses.letters = loose.collection { };
        }
      )).routes;

    expectedError = failure "rhizome: root > reader: uses `letters`: this collection has no name";
  };

  testUnnamedScopesFail = {
    expr =
      (collection "lost" {
        scope = loose.scope { };
      }).scope;

    expectedError = failure "rhizome: collection `lost`: `scope`: this scope has no name";
  };

  # Reading a fact's type needs no name, so `rec` is harmless there.
  testUnnamedFactsStillHaveATypes = {
    expr =
      (loose.collection {
        type = t.str;
      }).type.name;

    expected = "str";
  };

  testModulesRejectLooseValues = {
    expr =
      (rhizome.module {
        root = /test;
        path = /test/default.nix;
      } (_: _: { port = 8080; })).port;
    expectedError = failure "`port` is not a definition. Functions belong in `lib` and constants in `values`";
  };

  # A group passes typed input on to its members.
  testGroupsHoldMembers =
    let
      shout = unit "shout" (input: {
        type.text = t.str;
        provides = [ (message input.text) ];
      });

      pair = bundle "pair" (input: {
        type.text = t.str;
        includes = [
          (shout input)
          receiver
        ];
      });
    in
    {
      expr = reports (team { prefix = "hi"; } [ (pair { text = "hey"; }) ]);
      expected = [ [ "hey" ] ];
    };

  # Two groups naming one unit include it once, and a group leaves no
  # trace in the path.
  testGroupsShareMembers =
    let
      morning = bundle "morning" { includes = [ sender ]; };

      evening = bundle "evening" {
        includes = [
          sender
          receiver
        ];
      };
    in
    {
      expr = flows (
        team { prefix = "hi"; } [
          morning
          evening
        ]
      );

      expected = [
        "prefix: root > team[hi] -> root > team[hi] > sender"
        "message: root > team[hi] > sender -> root > team[hi] > receiver"
        "report: root > team[hi] > receiver -> root"
      ];
    };

  testGroupInputIsTypeChecked = {
    expr = reports (
      team { prefix = "hi"; } [
        (bundle "strict" { type.text = t.str; } { text = 1; })
      ]
    );

    expectedError = failure "strict: input: text: expected str, got a int";
  };

  # A group reads nothing, so what it holds cannot depend on a fact.
  testGroupsCannotUseFacts = {
    expr = reports (
      team { prefix = "hi"; } [
        (bundle "nosy" { uses.messages = message; })
      ]
    );

    expectedError = failure "nosy: unknown field `uses`";
  };

  testUnitsAreRecords = {
    expr = reports (team { prefix = "hi"; } [ (unit "bare" [ (message "hi") ]) ]);
    expectedError = failure "bare: a unit is a record, got a list";
  };

  testLoadMirrorsTheDirectory =
    let
      units = rhizome.load ../tests/fixtures/units { greeting = "hello"; };
    in
    {
      expr = {
        names = builtins.attrNames units;
        programs = builtins.attrNames units.programs;
        inherit (units.programs.values) shared;
        shout = units.programs.greeter.lib.shout "hi";
        named = units.programs.greeter.hello.name;
        path = units.programs.greeter.hello.address.path;
        namespace = units.programs.greeter.hello.address.namespace == toString ../tests/fixtures/units;

        file = units.programs.greeter.hello.file == ../tests/fixtures/units/programs/greeter.nix;

        # Files receive the arguments, and reach each other through `units`.
        said = (rhizome.eval { } units.programs.greeter.unit).collect units.platform.said;
      };

      expected = {
        names = [
          "platform"
          "programs"
        ];
        programs = [
          "greeter"
          "values"
        ];
        shared = "beside the files";
        shout = "hi!";
        named = "programs.greeter.hello";
        path = [
          "programs"
          "greeter"
        ];
        namespace = true;
        file = true;
        said = [ "hello" ];
      };
    };

  # A file returns an attrset, never a definition.
  testLoadRejectsBareDefinitions = {
    expr = (rhizome.load ../tests/fixtures/broken/shapes { inherit rhizome; }).bare;
    expectedError = failure "bare.nix must return an attrset of definitions";
  };

  # An attribute names what its own file defines, and nothing else.
  testLoadRejectsDefinitionsFromAnotherModule = {
    expr = (rhizome.load ../tests/fixtures/broken/shapes { inherit rhizome; }).borrowed.unit;
    expectedError = failure "`borrowed.unit` holds the unit `elsewhere.unit`, which another module named";
  };

  # Builders belong to the module that handed them out.
  testLoadRejectsAnotherModulesBuilders = {
    expr = (rhizome.load ../tests/fixtures/broken/shapes { inherit rhizome; }).smuggled.unit;
    expectedError = failure "`smuggled.unit` holds a unit made with another module's builders";
  };

  # A definition given its input is a use of it. A file may export one:
  # a host is an instance of the host scope, with nothing around it.
  testUsesOfAnotherModulesDefinitionsCanBeExported =
    let
      platform =
        rhizome.module
          {
            root = /test;
            path = /test/platform.nix;
          }
          (
            define: self: {
              scope = define.scope { };
              name = define.fact { scope = self.scope; };
              said = define.collection { };

              instance = self.scope.instance (input: {
                type.name = t.str;
                label = input.name;
                includes = [ (self.name input.name) ];
              });

              greeter = define.unit (input: {
                type.greeting = t.str;
                uses = { inherit (self) name; };
                provides = { name }: [ (self.said "${input.greeting}, ${name}") ];
              });
            }
          );

      hosts =
        rhizome.module
          {
            root = /test;
            path = /test/hosts.nix;
          }
          (
            _: self: {
              greeter = platform.greeter { greeting = "hello"; };
              unit = platform.instance { name = "nas"; } [ self.greeter ];
            }
          );
    in
    {
      expr = {
        said = (rhizome.eval { } hosts.unit).collect platform.said;
        inherit (hosts.unit) name;
      };

      expected = {
        said = [ "hello, nas" ];
        name = "platform.instance";
      };
    };

  # A scope holds nothing to tell it apart, so where it is exported does.
  testDefinitionsOfOneNameStayApart = {
    expr =
      let
        office = rhizome.module {
          root = /test;
          path = /test/default.nix;
        } (define: _: { scope = define.scope { }; });

        school = rhizome.module {
          root = /test;
          path = /test/default.nix;
        } (define: _: { scope = define.scope { }; });
      in
      office.scope.id == school.scope.id;

    expected = false;
  };

  testLoadSaysWhereAnUnnamedDefinitionWasWritten = {
    expr =
      (rhizome.eval { }
        (rhizome.load ../tests/fixtures/broken/shapes { inherit rhizome; }).recursive.unit
      ).routes;
    expectedError = failure "tests/fixtures/broken/shapes/recursive.nix:5";
  };

  testLoadRejectsLooseValues = {
    expr = (rhizome.load ../tests/fixtures/broken/shapes { inherit rhizome; }).loose.port;
    expectedError = failure "`loose.port` is not a definition. Functions belong in `lib` and constants in `values`";
  };

  testLoadRejectsTwoFilesForOneName = {
    expr = rhizome.load ../tests/fixtures/broken/twice { };
    expectedError = failure "`thing` is defined twice";
  };
}
