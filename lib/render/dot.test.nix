{ lib, rhizome, ... }:

let
  address = import ../address.nix { inherit lib; };

  inherit (rhizome) render;

  # Routes hold data, not strings: an address for the fact, and a trail
  # for each end.
  named = name: {
    address = address.local name;
    inherit name;
  };

  trail = map (name: {
    address = address.local name;
    label = null;
  });

  route = fact: from: to: {
    fact = named fact;
    from = trail from;
    to = trail to;
    single = false;
  };

  sender = [
    "root"
    "team"
    "sender"
  ];

  receiver = [
    "root"
    "team"
    "receiver"
  ];

  routes = [
    (route "message" sender receiver)
    (route "reply" sender receiver)
    (route "report" receiver [ "root" ])
    (
      route "prefix" [
        "root"
        "team"
      ] sender
      // {
        single = true;
      }
    )
  ];

  dot = render.dot { } routes;
in

{
  # Instances are clusters, nested as the tree is.
  testDotNestsInstances = {
    expr = map (text: lib.hasInfix text dot) [
      ''subgraph "cluster root" {''
      ''subgraph "cluster root > team" {''
      ''"root > team > sender" [label="sender"];''
    ];

    expected = [
      true
      true
      true
    ];
  };

  # A project decides what is printed. Where a node is stays its identity.
  testDotPrintsWhatDisplaySays = {
    expr =
      let
        loud = render.dot { display = { address, label }: lib.toUpper address.name; } routes;
      in
      map (text: lib.hasInfix text loud) [
        ''subgraph "cluster root > team" {''
        ''"root > team > sender" [label="SENDER"];''
        ''[label="MESSAGE\nREPLY"];''
      ];

    expected = [
      true
      true
      true
    ];
  };

  # Routes between the same two nodes share an edge.
  testDotMergesParallelRoutes = {
    expr = lib.hasInfix ''"root > team > sender" -> "root > team > receiver" [label="message\nreply"];'' dot;
    expected = true;
  };

  # An instance that writes a value appears as a node in its own cluster, and
  # single values are dashed.
  testDotDrawsInstanceWritersAndSingleValues = {
    expr = map (text: lib.hasInfix text dot) [
      ''"root > team" [label="team", shape=plaintext];''
      ''"root > team" -> "root > team > sender" [label="prefix", style=dashed''
    ];

    expected = [
      true
      true
    ];
  };

  testDotOfNothingIsAnEmptyGraph = {
    expr =
      lib.hasPrefix "digraph rhizome {" (render.dot { } [ ]) && lib.hasSuffix "}\n" (render.dot { } [ ]);
    expected = true;
  };
}
