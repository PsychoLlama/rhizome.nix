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

          unit = define.unit {
            uses.sender = self.sender;
            provides = { sender }: [ (self.letter "from ${sender}") ];
          };
        }
      );

  report = pkgs.callPackage rhizome.render.json {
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
  A report, checked against the schema it names. The schema is written by
  hand, and this is what keeps it in step with what `render.json` writes:
  it allows no field it does not describe.
*/
pkgs.runCommand "rhizome-report-schema"
  {
    nativeBuildInputs = [
      pkgs.check-jsonschema
      pkgs.jq
    ];
  }
  ''
    schema="$(jq --raw-output '."$schema"' ${report})"
    check-jsonschema --schemafile "''${schema#file://}" ${report}

    touch $out
  ''
