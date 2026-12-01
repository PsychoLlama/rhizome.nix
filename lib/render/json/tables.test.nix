{ lib, ... }:

let
  tables = import ./tables.nix {
    inherit lib;
    graph = import ../graph.nix { inherit lib; };
  };

  lab = name: path: {
    namespace = "/lab";
    root = "lab";
    inherit path name;
  };

  step = kind: label: address: { inherit address kind label; };

  root = [
    (step "instance" null {
      namespace = null;
      root = null;
      path = [ ];
      name = "fleet";
    })
  ];

  host = root ++ [ (step "instance" "nas" (lab "instance" [ "host" ])) ];
  dns = host ++ [ (step "component" null (lab "unit" [ "dns" ])) ];

  route = kind: address: from: to: {
    fact = { inherit address kind; };
    inherit from to;
  };

  routes = [
    (route "fact" (lab "name" [ "host" ]) host dns)
    (route "collection" (lab "record" [ "dns" ]) dns root)
    (route "collection" (lab "record" [ "dns" ]) dns root)
  ];

  result = tables routes;
in

{
  # Each thing once, with the tree first among the nodes.
  testTables = {
    expr = removeAttrs result [ "$schema" ];

    expected = {
      roots = [
        {
          id = 0;
          name = "lab";
          directory = "/lab";
        }
      ];

      definitions = [
        {
          id = 0;
          root = 0;
          kind = "collection";
          path = [ "dns" ];
          name = "record";
        }
        {
          id = 1;
          root = 0;
          kind = "component";
          path = [ "dns" ];
          name = "unit";
        }
        {
          id = 2;
          root = 0;
          kind = "instance";
          path = [ "host" ];
          name = "instance";
        }
        {
          id = 3;
          root = 0;
          kind = "fact";
          path = [ "host" ];
          name = "name";
        }
        {
          id = 4;
          root = null;
          kind = "instance";
          path = [ ];
          name = "fleet";
        }
      ];

      nodes = [
        {
          id = 0;
          parent = null;
          definition = 4;
          label = null;
        }
        {
          id = 1;
          parent = 0;
          definition = 2;
          label = "nas";
        }
        {
          id = 2;
          parent = 1;
          definition = 1;
          label = null;
        }
      ];

      # One per value, so two values between the same two nodes are two.
      routes = [
        {
          fact = 3;
          from = 1;
          to = 2;
        }
        {
          fact = 0;
          from = 2;
          to = 0;
        }
        {
          fact = 0;
          from = 2;
          to = 0;
        }
      ];
    };
  };

  # An editor reads the schema from where the file says it is.
  testTablesNameTheirSchema = {
    expr = lib.match "file:///.*routes\\.schema\\.json" result."$schema" != null;
    expected = true;
  };

  testSchemaDescribesEveryTable = {
    expr = lib.attrNames (lib.importJSON ./routes.schema.json).properties;
    expected = lib.attrNames result;
  };

  # One definition used in two places is two nodes.
  testUsesOfOneDefinitionAreSeparateNodes = {
    expr =
      map (node: { inherit (node) definition label; })
        (tables [
          (route "collection" (lab "record" [ "dns" ]) dns root)
          (route "collection" (lab "record" [ "dns" ]) (
            root
            ++ [
              (step "instance" "web" (lab "instance" [ "host" ]))
              (lib.last dns)
            ]
          ) root)
        ]).nodes;

    expected = [
      {
        definition = 3;
        label = null;
      }
      {
        definition = 2;
        label = "nas";
      }
      {
        definition = 1;
        label = null;
      }
      {
        definition = 2;
        label = "web";
      }
      {
        definition = 1;
        label = null;
      }
    ];
  };

  # Two projects may use one name, for the root too. The directory tells
  # them apart.
  testDirectoriesKeepRootsApart = {
    expr =
      let
        from =
          namespace:
          root
          ++ [
            (step "component" null {
              inherit namespace;
              root = "lab";
              path = [ "dns" ];
              name = "unit";
            })
          ];

        both = tables [
          (route "collection" (lab "record" [ "dns" ]) (from "/lab") root)
          (route "collection" (lab "record" [ "dns" ]) (from "/office") root)
        ];
      in
      {
        roots = map (root: root.directory) both.roots;
        components = lib.length (lib.filter (definition: definition.kind == "component") both.definitions);
      };

    expected = {
      roots = [
        "/lab"
        "/office"
      ];
      components = 2;
    };
  };

  # It is written out as JSON, so nothing in it may be a function.
  testTablesArePlainData = {
    expr =
      # The schema's path keeps the schema alive, which `fromJSON` refuses.
      lib.fromJSON (lib.unsafeDiscardStringContext (lib.strings.toJSON result)) == result;
    expected = true;
  };

  testTablesOfNothingAreEmpty = {
    expr = removeAttrs (tables [ ]) [ "$schema" ];

    expected = {
      roots = [ ];
      definitions = [ ];
      nodes = [ ];
      routes = [ ];
    };
  };
}
