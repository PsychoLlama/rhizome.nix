{ lib, ... }:

let
  address = import ../address.nix { inherit lib; };

  document = import ./document.nix {
    inherit lib address;
    graph = import ./graph.nix { inherit lib; };
    graphviz = import ./graphviz.nix { inherit lib; };
  };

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

  # The lines of a document that mention `text`, without their indentation.
  lines =
    text: document: map lib.trim (lib.filter (lib.hasInfix text) (lib.splitString "\n" document));
in

{
  # Instances are clusters, nested as the tree is. One that writes a value
  # is also a node in its own cluster. Routes between the same two nodes
  # share an edge, and single values are dashed.
  testDocument = {
    expr = document { inherit routes; };

    expected = ''
      digraph "rhizome" {
        newrank="true";
        rankdir="LR";
        edge [fontname="sans-serif", fontsize="10"];
        graph [color="gray60", fontname="sans-serif", style="rounded"];
        node [fontname="sans-serif", shape="box", style="rounded"];
        subgraph "cluster root" {
          label="root";
          "root" [label="root", shape="plaintext"];
          subgraph "cluster root > team" {
            label="team";
            "root > team" [label="team", shape="plaintext"];
            "root > team > receiver" [label="receiver"];
            "root > team > sender" [label="sender"];
          }
        }
        "root > team" -> "root > team > sender" [color="gray50", fontcolor="gray50", label="prefix", style="dashed"];
        "root > team > receiver" -> "root" [label="report"];
        "root > team > sender" -> "root > team > receiver" [label="message\nreply"];
      }
    '';
  };

  # A project decides what is printed. Where a node is stays its identity.
  testDocumentPrintsWhatDisplaySays = {
    expr = lines "sender" (document {
      inherit routes;
      display = { address, label }: lib.toUpper address.name;
    });

    expected = [
      ''"root > team > sender" [label="SENDER"];''
      ''"root > team" -> "root > team > sender" [color="gray50", fontcolor="gray50", label="PREFIX", style="dashed"];''
      ''"root > team > sender" -> "root > team > receiver" [label="MESSAGE\nREPLY"];''
    ];
  };

  # Two projects may use one name, for the root too. Their nodes are told
  # apart by where they were loaded from.
  testDocumentKeepsNamespacesApart = {
    expr =
      let
        from = namespace: [
          {
            address = address.local "root";
            label = null;
          }
          {
            address = {
              inherit namespace;
              root = "lab";
              path = [ "services" ];
              name = "unit";
            };
            label = null;
          }
        ];
      in
      lines "[label=\"lab:services.unit\"]" (document {
        routes = [
          (route "message" [ "root" ] [ "root" ] // { from = from "/lab"; })
          (route "message" [ "root" ] [ "root" ] // { from = from "/office"; })
        ];
      });

    expected = [
      ''"root > /lab:services.unit" [label="lab:services.unit"];''
      ''"root > /office:services.unit" [label="lab:services.unit"];''
    ];
  };

  testDocumentOfNothingIsAnEmptyGraph = {
    expr =
      lib.hasPrefix ''digraph "rhizome" {'' (document {
        routes = [ ];
      })
      &&
        lines "->" (document {
          routes = [ ];
        }) == [ ];
    expected = true;
  };
}
