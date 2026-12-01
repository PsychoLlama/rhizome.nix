{ pkgs, rhizome }:

let
  mail =
    rhizome.module
      {
        name = "test";
        root = ./.;
        path = ./mail.nix;
      }
      (
        define: self: {
          scope = define.scope { };
          sender = define.fact { scope = self.scope; };
          letter = define.collection { };

          office = self.scope.instance (input: {
            type.name = rhizome.types.str;
            label = input.name;
            includes = [ (self.sender input.name) ];
          });

          unit = define.component {
            uses.sender = self.sender;
            provides = { sender }: [ (self.letter "from ${sender}") ];
          };
        }
      );

  routes = pkgs.callPackage rhizome.render.json {
    inherit
      (rhizome.eval { name = "post"; } [
        (mail.office { name = "north"; } [ mail.unit ])
        (mail.office { name = "south"; } [ mail.unit ])
      ])
      routes
      ;
  };
in

/**
  A routes file, checked against the schema it names. The schema is written by
  hand, and this is what keeps it in step with what `render.json` writes:
  it allows no field it does not describe.
*/
pkgs.runCommand "rhizome-routes-schema"
  {
    nativeBuildInputs = [
      pkgs.check-jsonschema
      pkgs.jq
    ];
  }
  ''
    schema="$(jq --raw-output '."$schema"' ${routes})"
    check-jsonschema --schemafile "''${schema#file://}" ${routes}

    touch $out
  ''
