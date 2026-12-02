{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) host;

  t = rhizome.types;

  local =
    rhizome.module
      {
        name = "test";
        root = /test;
        path = /test/default.nix;
      }
      (
        define: self: {
          seen = define.collection { type = t.any; };

          instance = host.scope.instance (input: {
            label = input.name;
            type.name = t.str;
            includes = [ ];
          });

          ssh = define.component {
            provides = [ (host.nixos.module { services.openssh.enable = true; }) ];
          };

          # Stands in for whoever builds the machine.
          builder = define.component {
            uses.modules = host.nixos.module;
            provides = { modules }: [ (self.seen modules) ];
          };

          greeter = define.component {
            uses.name = host.name;
            provides = { name }: [ (self.seen "hello ${name}") ];
          };
        }
      );

  tree = members: rhizome.eval { name = "root"; } (local.instance { name = "ava"; } members);
in

{
  testModulesNameWhoStatedThem = {
    expr =
      (tree [
        local.ssh
        local.builder
      ]).collect
        local.seen;

    expected = [
      [
        {
          _file = /test/default.nix;
          imports = [ { services.openssh.enable = true; } ];
        }
      ]
    ];
  };

  testModuleSystemAcceptsThem = {
    expr =
      (lib.evalModules {
        modules = lib.head (
          (tree [
            (host.nixos.module { options.greeting = lib.mkOption { type = lib.types.str; }; })
            (host.nixos.module { greeting = "hello"; })
            local.builder
          ]).collect
            local.seen
        );
      }).config.greeting;

    expected = "hello";
  };

  testModulesMustBeRead = {
    expr = (tree [ local.ssh ]).routes;

    expectedError = {
      type = "ThrownError";
      msg = "provides `rhizome/host:nixos.module`, which nothing in root";
    };
  };

  testModulesStayOnTheirMachine = {
    expr = (rhizome.eval { name = "root"; } [ (host.nixos.module { }) ]).routes;

    expectedError = {
      type = "ThrownError";
      msg = "`rhizome/host:nixos.module` outside a `rhizome/host:scope` instance";
    };
  };

  testNameIsNotRequired = {
    expr = (tree [ ]).collect local.seen;
    expected = [ ];
  };

  testNameIsRequiredByItsReader = {
    expr = (tree [ local.greeter ]).collect local.seen;

    expectedError = {
      type = "ThrownError";
      msg = "test:greeter: uses `rhizome/host:name`, which";
    };
  };

  testNameReachesItsReader = {
    expr =
      (tree [
        (host.name "ava")
        local.greeter
      ]).collect
        local.seen;

    expected = [ "hello ava" ];
  };
}
