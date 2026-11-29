{ lib, ... }:

let
  address = import ./address.nix { inherit lib; };
  graph = import ./graph.nix { inherit lib address; };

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
in

{
  # An instance nothing flows to or from is still a node: it holds others.
  testNodesAreEveryEndAndTheInstancesAboveThem = {
    expr = map (node: removeAttrs node [ "trail" ]) (graph [ (route "message" sender receiver) ]).nodes;

    expected = [
      {
        id = "root";
        parent = null;
        instance = true;
      }
      {
        id = "root > team";
        parent = "root";
        instance = true;
      }
      {
        id = "root > team > receiver";
        parent = "root > team";
        instance = false;
      }
      {
        id = "root > team > sender";
        parent = "root > team";
        instance = false;
      }
    ];
  };

  testNodeKeepsItsTrail = {
    expr = (lib.last (graph [ (route "message" sender receiver) ]).nodes).trail;
    expected = map step sender;
  };

  testParallelRoutesShareAnEdge = {
    expr =
      (graph [
        (route "message" sender receiver)
        (route "reply" sender receiver)
        (route "reply" sender receiver)
      ]).edges;

    expected = [
      {
        from = "root > team > sender";
        to = "root > team > receiver";
        single = false;
        facts = [
          (address.local "message")
          (address.local "reply")
        ];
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
      map (node: node.id)
        (graph [
          (route "message" [ "root" ] [ "root" ] // { from = from "/lab"; })
          (route "message" [ "root" ] [ "root" ] // { from = from "/office"; })
        ]).nodes;

    expected = [
      "root"
      "root > /lab:services.unit"
      "root > /office:services.unit"
    ];
  };

  # A single value and a collection are drawn apart, so they are kept apart.
  testSingleValuesGetTheirOwnEdge = {
    expr =
      map (edge: edge.single)
        (graph [
          (route "message" sender receiver)
          (route "prefix" sender receiver // { single = true; })
        ]).edges;

    expected = [
      false
      true
    ];
  };

  # Renderings serialize it, so nothing in it may be a function.
  testGraphIsPlainData = {
    expr = lib.isString (lib.strings.toJSON (graph [ (route "message" sender receiver) ]));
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
