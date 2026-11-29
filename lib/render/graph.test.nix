{ lib, ... }:

let
  address = import ../address.nix { inherit lib; };
  graph = import ./graph.nix { inherit lib; };

  step = name: {
    address = address.local name;
    label = null;
  };

  route = fact: from: to: {
    fact = {
      address = address.local fact;
      name = fact;
    };
    from = map step from;
    to = map step to;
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

  # A node as its trail's names and whether it holds others.
  brief = node: {
    at = map (step: step.address.name) node.trail;
    inherit (node) instance;
  };
in

{
  # An instance nothing flows to or from is still a node: it holds others.
  testNodesAreEveryEndAndTheInstancesAboveThem = {
    expr = map brief (graph [ (route "message" sender receiver) ]).nodes;

    expected = [
      {
        at = [ "root" ];
        instance = true;
      }
      {
        at = [
          "root"
          "team"
        ];
        instance = true;
      }
      {
        at = receiver;
        instance = false;
      }
      {
        at = sender;
        instance = false;
      }
    ];
  };

  # A trail stays data, so a rendering can spell it however it likes.
  testNodeKeepsItsTrail = {
    expr = (lib.last (graph [ (route "message" sender receiver) ]).nodes).trail;
    expected = map step sender;
  };

  testEdgesAreOnePerRoute = {
    expr =
      (graph [
        (route "message" sender receiver)
        (route "prefix" [ "root" "team" ] sender // { single = true; })
      ]).edges;

    expected = [
      {
        fact = address.local "message";
        single = false;
        from = map step sender;
        to = map step receiver;
      }
      {
        fact = address.local "prefix";
        single = true;
        from = map step [
          "root"
          "team"
        ];
        to = map step sender;
      }
    ];
  };

  # Two projects may use one name. They are told apart by where they were
  # loaded from.
  testNamespacesKeepNodesApart = {
    expr =
      let
        from = namespace: [
          (step "root")
          {
            address = {
              inherit namespace;
              path = [ "services" ];
              name = "unit";
            };
            label = null;
          }
        ];
      in
      map (node: (lib.last node.trail).address.namespace)
        (graph [
          (route "message" [ "root" ] [ "root" ] // { from = from "/lab"; })
          (route "message" [ "root" ] [ "root" ] // { from = from "/office"; })
        ]).nodes;

    expected = [
      null
      "/lab"
      "/office"
    ];
  };

  # Renderings serialize it, so nothing in it may be a function.
  testGraphIsPlainData = {
    expr =
      let
        result = graph [ (route "message" sender receiver) ];
      in
      lib.fromJSON (lib.strings.toJSON result) == result;

    expected = true;
  };

  testGraphOfNothingIsEmpty = {
    expr = graph [ ];

    expected = {
      nodes = [ ];
      edges = [ ];
    };
  };
}
