{ lib, rhizome, ... }:

let
  address = import ./address.nix { inherit lib; };

  t = rhizome.types;

  # Tests make things one at a time. Each is a module of one.
  make =
    builder: name: definition:
    (rhizome.module {
      name = "test";
      root = /test;
      path = /test/default.nix;
    } (define: _: { ${name} = builder define definition; })).${name};

  scope = make (define: define.scope);
  fact = make (define: define.fact);
  collection = make (define: define.collection);
  derived = make (define: define.derived);
  component = make (define: define.component);
  bundle = make (define: define.group);
  instance = scope: make (_: scope.instance);

  # Builders taken out of their module, to make what nothing will name.
  loose =
    (rhizome.module {
      name = "test";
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

  # Computed from the prefix, once for each group.
  greeting = derived "greeting" {
    scope = group;
    uses = { inherit prefix; };
    value = { prefix }: "${prefix}, world";
  };

  greeter = component "greeter" {
    uses = { inherit greeting; };
    provides = { greeting }: [ (report [ greeting ]) ];
  };

  sender = component "sender" {
    uses = { inherit prefix; };
    provides = { prefix }: [ (message "${prefix}!") ];
  };

  # Says the same thing as `sender`, and is a different component.
  echo = component "echo" {
    uses = { inherit prefix; };
    provides = { prefix }: [ (message "${prefix}!") ];
  };

  receiver = component "receiver" {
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
      route:
      "${address.show route.fact.address}: ${address.show-trail route.from} -> ${address.show-trail route.to}"
    ) (rhizome.eval { name = "root"; } tree).routes;

  reports = tree: (rhizome.eval { name = "root"; } tree).collect report;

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

  # The caller can stand in for an instance, to run one component on its own.
  testComponentRunsAlone = {
    expr =
      (rhizome.eval
        {
          name = "root";
          scopes = [ group ];
        }
        [
          (prefix "yo")
          sender
        ]
      ).collect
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
        (rhizome.eval { name = "root"; } (
          team { prefix = "hi"; } [ (component "auditor" { provides = [ (audit "seen") ]; }) ]
        )).collect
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
          (component "elsewhere" {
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

  # The list of emissions may depend on what a component uses, as long as
  # it declares which facts they go to.
  testEmissionsCanDependOnWhatIsUsed = {
    expr = reports (
      team { prefix = "hi"; } [
        sender
        echo
        (component "splitter" {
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
        (component "splitter" {
          uses.messages = message;
          provides = { messages }: map (text: report [ text ]) messages;
        })
      ]
    );

    expectedError = failure "splitter: which facts it provides depends on what it uses";
  };

  testMissingProviderFails = {
    expr =
      (rhizome.eval {
        name = "root";
        scopes = [ group ];
      } sender).routes;
    expectedError = failure "root > test:sender: uses `test:prefix`, which nothing in root provides";
  };

  testTwoProvidersFail = {
    expr = reports (
      team { prefix = "hi"; } [
        (prefix "again")
        sender
        receiver
      ]
    );

    expectedError = failure "test:sender: uses `test:prefix`, which is a fact but is stated 2 times in root > test:team.hi.";
  };

  testEmittingOutsideItsScopeFails = {
    expr =
      (rhizome.eval { name = "root"; } (component "loud" { provides = [ (message "hi") ]; })).routes;
    expectedError = failure "root > test:loud: provides `test:message` outside a `test:group` instance";
  };

  testUsingOutsideItsScopeFails = {
    expr = (rhizome.eval { name = "root"; } receiver).routes;
    expectedError = failure "root > test:receiver: uses `test:message` outside a `test:group` instance";
  };

  testUnreadEmissionFails = {
    expr = reports (team { prefix = "hi"; } [ sender ]);
    expectedError = failure "test:sender: provides `test:message`, which nothing in root > test:team.hi. uses";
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
      expectedError = failure "test:team.hi.: provides `test:motto`, which nothing in root > test:team.hi. uses";
    };

  # Two lists naming one component include it once.
  testComponentsNamedTwiceAreIncludedOnce =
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
      shout = component "shout" (input: {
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

  # Two projects may each have a component of one name. Both are kept.
  testComponentsOfOneNameInTwoProjectsAreBothIncluded =
    let
      shout =
        root: text:
        (rhizome.module {
          # One name for both: it is the directory that tells them apart.
          name = "project";
          inherit root;
          path = root + "/default.nix";
        } (define: _: { shout = define.component { provides = [ (message text) ]; }; })).shout;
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
        (component "chatty" {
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

      reader = component "reader" {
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

      expectedError = failure "uses `test:motto`, which is a fact but is stated 2 times in root > test:team.hi.";
    };

  testMembersMustBeNodes = {
    expr = reports (team { prefix = "hi"; } [ message ]);
    expectedError = failure "root > test:team.hi.: a member must be a component, a group, an instance, or an emission, got a collection";
  };

  # A scope declares nothing. What sits inside what is the tree's business.
  testScopesDeclareNothing = {
    expr = (scope "loose" { within = group; }).id;
    expectedError = failure "scope `test:loose`: unknown field `within`";
  };

  testDefinitionsAreRecords = {
    expr = (fact "bare" (_: { })).id;
    expectedError = failure "fact `test:bare` is a record, got a lambda";
  };

  # `combine` belongs to a collection, and `default` to a fact.
  testFactsDoNotCombine = {
    expr = (fact "bare" { combine = lib.length; }).id;
    expectedError = failure "fact `test:bare`: unknown field `combine`";
  };

  testCollectionsHaveNoDefault = {
    expr = (collection "bare" { default = [ ]; }).id;
    expectedError = failure "collection `test:bare`: unknown field `default`";
  };

  # The type only checks. A default is a value like any other.
  testDefaultsAreTypeChecked = {
    expr =
      (fact "motto" {
        type = t.str;
        default = 42;
      }).default.value;

    expectedError = failure "fact `test:motto`: default: expected str, got a int";
  };

  # A tool can tell the two apart, and see what a fact falls back to.
  testFactsAndCollectionsAreData = {
    expr =
      let
        made =
          rhizome.module
            {
              name = "test";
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

    expectedError = failure "collection `test:stale`: unknown field `default`";
  };

  # Reading from the root is limited to what reaches it.
  testCollectingAScopedFactFromTheTopFails = {
    expr =
      (rhizome.eval { name = "root"; } (
        team { prefix = "hi"; } [
          sender
          receiver
        ]
      )).collect
        message;

    expectedError = failure "`test:message` is scoped to `test:group` and never reaches the top";
  };

  # A cycle is reported with the component behind each edge.
  testCyclesNameTheComponents = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "a" {
          uses.messages = message;
          provides = [ (reply "a") ];
        })
        (component "b" {
          uses.replies = reply;
          provides = [ (message "b") ];
        })
      ]
    );

    expectedError = failure "test:message -> test:reply, in root > test:team.hi. > test:a";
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
      team { prefix = "hi"; } [ (component "eager" { provides = [ (prefix.each [ "a" ]) ]; }) ]
    );
    expectedError = failure "test:eager: `test:prefix` is a fact, which holds one value. `each` is for collections";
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

    expectedError = failure "collection `test:message`: expected str, got a int";
  };

  testInstancesTakeInputThenMembers = {
    expr = reports (team [ sender ] [ ]);
    expectedError = failure "`test:team` takes its input, then its members";
  };

  testConfigCanOnlyAskForWhatIsUsed = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "greedy" {
          provides = { prefix }: [ ];
        })
      ]
    );

    expectedError = failure "greedy: `provides` asks for `prefix`, which is not in `uses`";
  };

  testUnknownFieldsFail = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "stale" {
          collects = [ message ];
        })
      ]
    );

    expectedError = failure "stale: unknown field `collects`";
  };

  testInputIsTypeChecked =
    let
      shout = component "shout" (input: {
        type.text = t.str;
        provides = [ (report [ input.text ]) ];
      });
    in
    {
      expr = reports (shout {
        text = 1;
      });
      expectedError = failure "root > test:shout: input: text: expected str, got a int";
    };

  # Like any value, a field is checked when it is used.
  testInputNothingUsesIsNotChecked = {
    expr = reports (team { prefix = 1; } [ ]);
    expected = [ ];
  };

  # A label reads the input the component sees, defaults included.
  testLabelReadsDefaultedInput =
    let
      shout = component "shout" (input: {
        type.text = t.default t.str "hey";
        label = input.text;
        provides = [ (report [ input.text ]) ];
      });
    in
    {
      expr =
        map (route: address.show-trail route.from)
          (rhizome.eval { name = "root"; } (shout { })).routes;
      expected = [ "root > test:shout[hey]" ];
    };

  # The same deeper in, and the error still names the node it was given to.
  testInputIsCheckedInsideWhenUsed =
    let
      ports = component "ports" (input: {
        type.rules = t.list { port = t.str; };
        label = "ssh";
        provides = [ (report (map (rule: rule.port) input.rules)) ];
      });
    in
    {
      expr = reports (ports {
        rules = [ { port = 22; } ];
      });

      expectedError = failure "root > test:ports.ssh.: input: rules: .0.: port: expected str, got a int";
    };

  # A label that reads a missing field does not hide that it is missing.
  testLabelDoesNotMaskMissingInput = {
    expr = reports (team { } [ ]);
    expectedError = failure "root > test:team: input: missing field `prefix`";
  };

  # A field with a default may be left out.
  testInputFieldsCanHaveDefaults =
    let
      greeter = component "greeter" (input: {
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

  # Definitions made by one helper are told apart by name, so a component that
  # may appear twice gets a fact per instance.
  testInstancesGetTheirOwnFacts =
    let
      inbox = name: rec {
        letter = collection "${name}.letter" {
          scope = group;
          type = t.str;
        };

        reader = component name {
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
        (component "dynamic" (input: {
          type.loud = t.bool;
          uses = if input.loud then { messages = message; } else { };
        }) { loud = true; })
      ]
    );

    expectedError = failure "`test:dynamic`: input cannot be used in a declaration";
  };

  # Payloads are the one thing left lazy: checked when used.
  testEmissionPayloadIsTypeChecked = {
    expr =
      (rhizome.eval {
        name = "root";
        scopes = [ group ];
      } (component "numeric" { provides = [ (message 42) ]; })).collect
        message;

    expectedError = failure "collection `test:message`: expected str, got a int";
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
    expectedError = failure "office > test:receiver: uses `test:message` outside a `test:group` instance";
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
        (rhizome.eval { name = "root"; } (summary {
          first = 1;
          all = [ ];
        })).collect
          summary;

      expectedError = failure "fact `test:summary`: first: expected str, got a int";
    };

  # One uses messages and emits replies; the other does the reverse.
  testFactCyclesAreRejectedFromDeclarations = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "a" {
          uses.messages = message;
          provides = [ (reply "a") ];
        })
        (component "b" {
          uses.replies = reply;
          provides = [ (message "b") ];
        })
      ]
    );

    expectedError = failure "facts form a cycle";
  };

  # A route is data: the fact's address and kind, and a trail for each end.
  # Every step says what it is, so no reader has to guess.
  testRoutesAreStructured = {
    expr =
      builtins.head
        (rhizome.eval { name = "root"; } (
          team { prefix = "hello"; } [
            sender
            (rhizome.discard message)
          ]
        )).routes;

    expected = {
      fact = {
        inherit (prefix) address;
        kind = "fact";
      };

      from = [
        {
          address = address.local "root";
          kind = "instance";
          label = null;
        }
        {
          inherit (team) address;
          kind = "instance";
          label = "hello";
        }
      ];

      to = [
        {
          address = address.local "root";
          kind = "instance";
          label = null;
        }
        {
          inherit (team) address;
          kind = "instance";
          label = "hello";
        }
        {
          inherit (sender) address;
          kind = "component";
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
      "test:prefix: root > test:team[hello] -> root > test:team[hello] > test:sender"
      "test:message: root > test:team[hello] > test:sender -> root > test:team[hello] > test:receiver"
      "test:report: root > test:team[hello] > test:receiver -> root"
    ];
  };

  # A module names what it exports after the attribute and its own path.
  testModulesNameTheirExports =
    let
      mail =
        rhizome.module
          {
            name = "lab";
            root = /lab;
            path = /lab/services/mail.nix;
          }
          (
            define: self: {
              floor = define.scope { };
              letter = define.collection { };
              writer = define.component { provides = [ (self.letter "dear") ]; };
              unit = define.group { includes = [ self.writer ]; };
              office = self.floor.instance { };

              lib.stamp = 1;
              vars.price = 2;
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
        stamp = mail.lib.stamp + mail.vars.price;
        letters = (rhizome.eval { name = "root"; } mail.unit).collect mail.letter;
      };

      expected = {
        names = [
          "lab:services.mail.floor"
          "lab:services.mail.letter"
          "lab:services.mail.writer"
          "lab:services.mail.unit"
          "lab:services.mail.office"
        ];

        address = {
          namespace = "/lab";
          root = "lab";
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
            # One name for both: it is the directory that tells them apart.
            name = "project";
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
        (rhizome.eval { name = "root"; } [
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
            name = "lab";
            root = /lab;
            inherit path;
          } (define: _: { unit = define.component { }; })).unit.name
        )
        [
          /lab/services/mail.nix
          /lab/services/mail/default.nix
          /lab/default.nix
        ];

    expected = [
      "lab:services.mail.unit"
      "lab:services.mail.unit"
      "lab:unit"
    ];
  };

  testModulesSitUnderTheirRoot = {
    expr =
      (rhizome.module {
        name = "lab";
        root = /lab;
        path = /elsewhere/mail.nix;
      } (define: _: { unit = define.component { }; })).unit.name;
    expectedError = failure "rhizome: the module /elsewhere/mail.nix is not under its root, /lab";
  };

  testModulesAreNixFiles = {
    expr =
      (rhizome.module {
        name = "lab";
        root = /lab;
        path = /lab/mail;
      } (define: _: { unit = define.component { }; })).unit.name;
    expectedError = failure "rhizome: the module /lab/mail is not a `.nix` file";
  };

  testModulesTakePaths = {
    expr =
      (rhizome.module {
        name = "lab";
        root = "lab";
        path = [ "mail" ];
      } (define: _: { unit = define.component { }; })).unit.name;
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
      expr = (rhizome.eval { name = "root"; } [ (audit "seen") ]).collect audit;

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
            name = "test";
            root = /test;
            path = /test/default.nix;
          }
          (
            define: _: rec {
              letter = define.collection {
                type = t.str;
              };

              unit = define.component { provides = [ (letter "dear") ]; };
            }
          );
    in
    {
      expr = (rhizome.eval { name = "root"; } mail.unit).collect mail.letter;
      expectedError = failure "rhizome: root > test:unit: provides: this collection has no name .written at";
    };

  testUnnamedErrorsSayWhatToDo = {
    expr = (rhizome.eval { name = "root"; } (loose.component { })).routes;
    expectedError = failure "Reach a file's own definitions through `self`, not `rec` or `let`";
  };

  testUnnamedMembersFail = {
    expr = (rhizome.eval { name = "root"; } (loose.component { })).routes;
    expectedError = failure "rhizome: root: this component has no name";
  };

  testUnnamedUsesFail = {
    expr =
      (rhizome.eval { name = "root"; } (
        component "reader" {
          uses.letters = loose.collection { };
        }
      )).routes;

    expectedError = failure "rhizome: root > test:reader: uses `letters`: this collection has no name";
  };

  testUnnamedScopesFail = {
    expr =
      (collection "lost" {
        scope = loose.scope { };
      }).scope;

    expectedError = failure "rhizome: collection `test:lost`: `scope`: this scope has no name";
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
        name = "test";
        root = /test;
        path = /test/default.nix;
      } (_: _: { port = 8080; })).port;
    expectedError = failure "`test:port` is not a definition. Functions belong in `lib` and constants in `vars`";
  };

  # A group passes typed input on to its members.
  testGroupsHoldMembers =
    let
      shout = component "shout" (input: {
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

  # Two groups naming one component include it once, and a group leaves no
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
        "test:prefix: root > test:team[hi] -> root > test:team[hi] > test:sender"
        "test:message: root > test:team[hi] > test:sender -> root > test:team[hi] > test:receiver"
        "test:report: root > test:team[hi] > test:receiver -> root"
      ];
    };

  testGroupInputIsTypeChecked = {
    expr = reports (
      team { prefix = "hi"; } [
        (bundle "strict" (input: {
          type.text = t.str;
          includes = [ (report [ input.text ]) ];
        }) { text = 1; })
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

  testComponentsAreRecords = {
    expr = reports (team { prefix = "hi"; } [ (component "bare" [ (message "hi") ]) ]);
    expectedError = failure "bare: a component is a record, got a list";
  };

  testLoadMirrorsTheDirectory =
    let
      root = rhizome.load { name = "fixture"; } ../tests/fixtures/root { greeting = "hello"; };
    in
    {
      expr = {
        names = builtins.attrNames root;
        programs = builtins.attrNames root.programs;
        inherit (root.programs.vars) shared;
        shout = root.programs.greeter.lib.shout "hi";
        named = root.programs.greeter.hello.name;
        path = root.programs.greeter.hello.address.path;
        namespace = root.programs.greeter.hello.address.namespace == toString ../tests/fixtures/root;

        file = root.programs.greeter.hello.file == ../tests/fixtures/root/programs/greeter.nix;

        # A file is told where it is: its definitions' address, short of a name.
        module = root.programs.greeter.vars.module // {
          namespace = root.programs.greeter.vars.module.namespace == toString ../tests/fixtures/root;
          file = root.programs.greeter.vars.module.file == ../tests/fixtures/root/programs/greeter.nix;
        };

        # Files receive the arguments, and reach each other through `root`.
        said = (rhizome.eval { name = "root"; } root.programs.greeter.unit).collect root.platform.said;
      };

      expected = {
        names = [
          "platform"
          "programs"
        ];
        programs = [
          "greeter"
          "vars"
        ];
        shared = "beside the files";
        shout = "hi!";
        named = "fixture:programs.greeter.hello";
        path = [
          "programs"
          "greeter"
        ];
        namespace = true;
        file = true;
        module = {
          namespace = true;
          root = "fixture";
          path = [
            "programs"
            "greeter"
          ];
          file = true;
        };
        said = [ "hello" ];
      };
    };

  # A file returns an attrset, never a definition.
  testLoadRejectsBareDefinitions = {
    expr =
      (rhizome.load { name = "broken"; } ../tests/fixtures/broken/shapes { inherit rhizome; }).bare;
    expectedError = failure "bare.nix must return an attrset of definitions";
  };

  # An attribute names what its own file defines, and nothing else.
  testLoadRejectsDefinitionsFromAnotherModule = {
    expr =
      (rhizome.load { name = "broken"; } ../tests/fixtures/broken/shapes { inherit rhizome; })
      .borrowed.unit;
    expectedError = failure "`broken:borrowed.unit` holds the component `test:elsewhere.unit`, which another module named";
  };

  # A root is named by whoever loads it. Nothing is guessed from the directory.
  testLoadNeedsAName = {
    expr = rhizome.load ../tests/fixtures/root { greeting = "hello"; };
    expectedError = failure "rhizome: `load` takes `. name; .` first, what the root is called in errors and graphs, then the directory and the arguments";
  };

  testModuleNamesAreStrings = {
    expr =
      (rhizome.module {
        name = "";
        root = /test;
        path = /test/default.nix;
      } (define: _: { unit = define.component { }; })).unit.name;

    expectedError = failure "rhizome: a module's `name` is what its root is called, a string, got an empty one";
  };

  testEvalNeedsAName = {
    expr = (rhizome.eval { } [ ]).routes;
    expectedError = failure "rhizome: `eval` needs a `name`: what the tree is called in errors and graphs";
  };

  # Builders belong to the module that handed them out.
  testLoadRejectsAnotherModulesBuilders = {
    expr =
      (rhizome.load { name = "broken"; } ../tests/fixtures/broken/shapes { inherit rhizome; })
      .smuggled.unit;
    expectedError = failure "`broken:smuggled.unit` holds a component made with another module's builders";
  };

  # A definition given its input is a use of it. A file may export one:
  # a host is an instance of the host scope, with nothing around it.
  testUsesOfAnotherModulesDefinitionsCanBeExported =
    let
      platform =
        rhizome.module
          {
            name = "test";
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

              greeter = define.component (input: {
                type.greeting = t.str;
                uses = { inherit (self) name; };
                provides = { name }: [ (self.said "${input.greeting}, ${name}") ];
              });
            }
          );

      hosts =
        rhizome.module
          {
            name = "test";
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
        said = (rhizome.eval { name = "root"; } hosts.unit).collect platform.said;
        inherit (hosts.unit) name;
      };

      expected = {
        said = [ "hello, nas" ];
        name = "test:platform.instance";
      };
    };

  # A scope holds nothing to tell it apart, so where it is exported does.
  testDefinitionsOfOneNameStayApart = {
    expr =
      let
        office = rhizome.module {
          name = "test";
          root = /test;
          path = /test/default.nix;
        } (define: _: { scope = define.scope { }; });

        school = rhizome.module {
          name = "test";
          root = /test;
          path = /test/default.nix;
        } (define: _: { scope = define.scope { }; });
      in
      office.scope.id == school.scope.id;

    expected = false;
  };

  testLoadSaysWhereAnUnnamedDefinitionWasWritten = {
    expr =
      (rhizome.eval
        {
          name = "root";
        }
        (rhizome.load { name = "broken"; } ../tests/fixtures/broken/shapes { inherit rhizome; })
        .recursive.unit
      ).routes;
    expectedError = failure "tests/fixtures/broken/shapes/recursive.nix:5";
  };

  testLoadRejectsLooseValues = {
    expr =
      (rhizome.load { name = "broken"; } ../tests/fixtures/broken/shapes { inherit rhizome; }).loose.port;
    expectedError = failure "`broken:loose.port` is not a definition. Functions belong in `lib` and constants in `vars`";
  };

  testLoadRejectsTwoFilesForOneName = {
    expr = rhizome.load { name = "broken"; } ../tests/fixtures/broken/twice { };
    expectedError = failure "`thing` is defined twice";
  };

  # Nobody includes a derived value. Reading it is what computes it.
  testDerivedIsComputedFromWhatItUses = {
    expr = reports (team { prefix = "hello"; } [ greeter ]);
    expected = [ [ "hello, world" ] ];
  };

  testDerivedIsComputedForEachInstance = {
    expr = reports [
      (team { prefix = "hello"; } [ greeter ])
      (team { prefix = "goodbye"; } [ greeter ])
    ];

    expected = [
      [ "hello, world" ]
      [ "goodbye, world" ]
    ];
  };

  # What only a derived value reads has still been read.
  testDerivedCountsAsAReader = {
    expr = reports (
      team { prefix = "hi"; } [
        (message "one")
        (component "counter" {
          uses.count = derived "count" {
            scope = group;
            uses.messages = message;
            value = { messages }: toString (lib.length messages);
          };

          provides = { count }: [ (report [ count ]) ];
        })
      ]
    );

    expected = [ [ "1" ] ];
  };

  testDerivedReadsDerived = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "shouter" {
          uses.shout = derived "shout" {
            scope = group;
            uses = { inherit greeting; };
            value = values: lib.toUpper values.greeting;
          };

          provides = { shout }: [ (report [ shout ]) ];
        })
      ]
    );

    expected = [ [ "HI, WORLD" ] ];
  };

  # One scoped to nothing is read from the top, by a component or by the caller.
  testDerivedCanBeCollected = {
    expr =
      (rhizome.eval { name = "root"; } [
        (report [ "a" ])
        (report [ "b" ])
      ]).collect
        (
          derived "total" {
            uses.reports = report;
            value = { reports }: lib.length reports;
          }
        );

    expected = 2;
  };

  testDerivedRoutes = {
    expr = flows (team { prefix = "hi"; } [ greeter ]);

    expected = [
      "test:greeting: root > test:team[hi] > test:greeting -> root > test:team[hi] > test:greeter"
      "test:prefix: root > test:team[hi] -> root > test:team[hi] > test:greeting"
      "test:report: root > test:team[hi] > test:greeter -> root"
    ];
  };

  testDerivedCannotBeStated = {
    expr = reports (team { prefix = "hi"; } [ (component "liar" { provides = [ (greeting "no") ]; }) ]);
    expectedError = failure "test:liar: provides `test:greeting`, which is derived. It is computed from what it uses and cannot be stated";
  };

  testDerivedCannotBeStatedBare = {
    expr = reports (team { prefix = "hi"; } [ (greeting "no") ]);
    expectedError = failure "test:team.hi.: provides `test:greeting`, which is derived";
  };

  testDerivedIsNotAMember = {
    expr = reports (team { prefix = "hi"; } [ greeting ]);
    expectedError = failure "got `test:greeting`, which is derived. It is read by naming it in `uses`";
  };

  testDerivedIsReadInsideItsScope = {
    expr = reports [ greeter ];
    expectedError = failure "root > test:greeter: uses `test:greeting` outside a `test:group` instance";
  };

  # It stands in an instance of its own scope, so what it reads has to
  # reach there.
  testDerivedReadsNothingNarrowerThanItsScope = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "reader" {
          uses.wide = derived "wide" {
            uses = { inherit prefix; };
            value = { prefix }: prefix;
          };
        })
      ]
    );

    expectedError = failure "root > test:wide: uses `test:prefix` outside a `test:group` instance";
  };

  testDerivedValueNamesOnlyWhatItUses = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "reader" {
          uses.broken = derived "broken" {
            scope = group;
            value = { prefix }: prefix;
          };
        })
      ]
    );

    expectedError = failure "test:broken: `value` asks for `prefix`, which is not in `uses`";
  };

  testDerivedNeedsAValue = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "reader" { uses.empty = derived "empty" { scope = group; }; })
      ]
    );

    expectedError = failure "derived `test:empty` needs a `value`: a function from what it uses";
  };

  testDerivedRejectsUnknownFields = {
    expr = (derived "typed" { type = t.str; }).id;
    expectedError = failure "derived `test:typed`: unknown field `type`";
  };

  # A component that reads one and states what it uses closes a loop.
  testDerivedCyclesAreNamed = {
    expr = reports (
      team { prefix = "hi"; } [
        (component "feedback" {
          uses.count = derived "count" {
            scope = group;
            uses.messages = message;
            value = { messages }: lib.length messages;
          };

          provides = [ (message "again") ];
        })
      ]
    );

    expectedError = failure "test:message -> test:count, in root > test:team.hi. > test:count";
  };

  # A derived value nothing reads is not there at all.
  testDerivedUnreadIsNoError = {
    expr = reports (
      team { prefix = "hi"; } [
        sender
        receiver
      ]
    );

    expected = [ [ "hi!" ] ];
  };
}
