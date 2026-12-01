{ lib, ... }:

let
  address = import ../address.nix { inherit lib; };
  graph = import ./graph.nix { inherit lib; };

  step = kind: name: {
    address = address.local name;
    inherit kind;
    label = null;
  };

  # Instances on the way down, then a component.
  component =
    names: map (step "instance") (lib.init names) ++ [ (step "component" (lib.last names)) ];

  route = fact: from: to: {
    fact = {
      address = address.local fact;
      kind = "collection";
    };
    inherit from to;
  };

  sender = component [
    "root"
    "team"
    "sender"
  ];

  receiver = component [
    "root"
    "team"
    "receiver"
  ];

  team = map (step "instance") [
    "root"
    "team"
  ];

  names = map (step: step.address.name);
in

{
  # An instance nothing flows to or from is still a node: it holds others.
  testNodesAreEveryEndAndTheInstancesAboveThem = {
    expr = map (node: names node.trail) (graph [ (route "message" sender receiver) ]).nodes;

    expected = [
      [ "root" ]
      [
        "root"
        "team"
      ]
      [
        "root"
        "team"
        "receiver"
      ]
      [
        "root"
        "team"
        "sender"
      ]
    ];
  };

  # A trail stays data, so a rendering can spell it however it likes.
  testNodeKeepsItsTrail = {
    expr = (lib.last (graph [ (route "message" sender receiver) ]).nodes).trail;
    expected = sender;
  };

  # What a node is comes from its last step, never from what is around it.
  testNodeSaysWhatItIs = {
    expr = map (node: (lib.last node.trail).kind) (graph [ (route "message" team team) ]).nodes;

    expected = [
      "instance"
      "instance"
    ];
  };

  testEdgesAreOnePerRoute = {
    expr =
      (graph [
        (route "message" sender receiver)
        (route "message" sender receiver)
      ]).edges;

    expected = [
      (route "message" sender receiver)
      (route "message" sender receiver)
    ];
  };

  # Two projects may use one name. They are told apart by where they were
  # loaded from.
  testNamespacesKeepNodesApart = {
    expr =
      let
        from = namespace: [
          (step "instance" "root")
          {
            address = {
              inherit namespace;
              path = [ "services" ];
              name = "unit";
            };
            kind = "component";
            label = null;
          }
        ];

        root = [ (step "instance" "root") ];
      in
      map (node: (lib.last node.trail).address.namespace)
        (graph [
          (route "message" (from "/lab") root)
          (route "message" (from "/office") root)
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
