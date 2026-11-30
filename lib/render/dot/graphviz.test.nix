{ lib, ... }:

let
  graphviz = import ./graphviz.nix { inherit lib; };
in

{
  testDigraphPrintsEveryPart = {
    expr = graphviz.digraph {
      name = "post";
      attrs.rankdir = "LR";
      defaults.node.shape = "box";

      nodes = [ { id = "desk"; } ];

      subgraphs = [
        {
          name = "cluster office";
          attrs.label = "Office";

          nodes = [
            {
              id = "clerk";
              attrs = {
                label = "Clerk";
                shape = "plaintext";
              };
            }
          ];
        }
      ];

      edges = [
        {
          from = "clerk";
          to = "desk";
          attrs.label = "letter";
        }
      ];
    };

    expected = ''
      digraph "post" {
        rankdir="LR";
        node [shape="box"];
        "desk";
        subgraph "cluster office" {
          label="Office";
          "clerk" [label="Clerk", shape="plaintext"];
        }
        "clerk" -> "desk" [label="letter"];
      }
    '';
  };

  testSubgraphsNest = {
    expr = graphviz.digraph {
      name = "outer";

      subgraphs = [
        {
          name = "middle";
          subgraphs = [ { name = "inner"; } ];
        }
      ];
    };

    expected = ''
      digraph "outer" {
        subgraph "middle" {
          subgraph "inner" {
          }
        }
      }
    '';
  };

  # Any text is a safe id or value, and a newline breaks a label's line.
  testTextIsQuotedAndEscaped = {
    expr = graphviz.digraph {
      name = "quotes";

      nodes = [
        {
          id = ''say "hi"'';
          attrs.label = "one\ntwo\\three";
        }
      ];
    };

    expected = ''
      digraph "quotes" {
        "say \"hi\"" [label="one\ntwo\\three"];
      }
    '';
  };

  testMisspeltFieldIsAnError = {
    expr = graphviz.digraph {
      name = "outer";
      subgraphs = [
        {
          name = "inner";
          node = [ ];
        }
      ];
    };

    expectedError = {
      type = "ThrownError";
      msg = "rhizome: graphviz: `inner`: unknown field `node`";
    };
  };

  testMisspeltNodeFieldIsAnError = {
    expr = graphviz.digraph {
      name = "outer";
      nodes = [
        {
          id = "a";
          attr.label = "A";
        }
      ];
    };

    expectedError = {
      type = "TypeError";
      msg = ".*unexpected argument 'attr'.*";
    };
  };
}
