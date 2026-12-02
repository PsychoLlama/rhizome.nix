{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) flake nixpkgs;
  inherit (flake) export;

  source = ../../tests/fixtures/nixpkgs;

  local =
    rhizome.module
      {
        name = "test";
        root = /test;
        path = /test/default.nix;
      }
      (
        define: self: {
          # Exports one of everything, made from the system's set.
          builder = define.component {
            uses.pkgs = nixpkgs.pkgs;

            provides =
              { pkgs }:
              [
                (export.packages { hello = "/nix/store/hello-${pkgs.system}"; })
                (export.dev-shells { default = "/nix/store/shell-${pkgs.system}"; })
                (export.checks { lint = "/nix/store/lint-${pkgs.system}"; })
                (export.apps {
                  hello = {
                    type = "app";
                    program = "/nix/store/hello-${pkgs.system}/bin/hello";
                  };
                })
              ];
          };
        }
      );

  system =
    name:
    flake.per-system.instance {
      inherit source;
      system = name;
    };

  # Something in a package set must read it.
  unused = rhizome.discard nixpkgs.pkgs;

  outputs = tree: (rhizome.eval { name = "root"; } tree).collect flake.outputs;

  failure = msg: {
    type = "ThrownError";
    inherit msg;
  };
in

{
  testEachSystemExportsItsOwn = {
    expr =
      let
        result = outputs [
          (system "x86_64-linux" [ local.builder ])
          (system "aarch64-darwin" [ local.builder ])
        ];
      in
      {
        inherit (result)
          packages
          devShells
          checks
          ;

        apps = result.apps.x86_64-linux;
      };

    expected = {
      packages = {
        x86_64-linux.hello = "/nix/store/hello-x86_64-linux";
        aarch64-darwin.hello = "/nix/store/hello-aarch64-darwin";
      };
      devShells = {
        x86_64-linux.default = "/nix/store/shell-x86_64-linux";
        aarch64-darwin.default = "/nix/store/shell-aarch64-darwin";
      };
      checks = {
        x86_64-linux.lint = "/nix/store/lint-x86_64-linux";
        aarch64-darwin.lint = "/nix/store/lint-aarch64-darwin";
      };
      apps.hello = {
        type = "app";
        program = "/nix/store/hello-x86_64-linux/bin/hello";
        meta = { };
      };
    };
  };

  # A system is named under an output only where it exported to it.
  testSystemIsLeftOutOfWhatItDidNotExport = {
    expr = outputs [
      (system "x86_64-linux" [
        unused
        (export.checks { lint = "/nix/store/lint"; })
      ])
      (system "aarch64-darwin" [
        unused
        (export.packages { hello = "/nix/store/hello"; })
      ])
    ];

    expected = {
      checks.x86_64-linux.lint = "/nix/store/lint";
      packages.aarch64-darwin.hello = "/nix/store/hello";
    };
  };

  testSystemWithTwoInstancesFails = {
    expr = outputs [
      (system "x86_64-linux" [ unused ])
      (system "x86_64-linux" [ unused ])
    ];

    expectedError = failure "rhizome: flake system `x86_64-linux` has 2 instances";
  };

  # Naming everything a flake returns, down to each package, imports no
  # package set and evaluates nothing exported.
  testOutputsAreNamedWithoutBeingEvaluated =
    let
      unevaluated =
        name:
        flake.per-system.instance {
          source = ../../tests/fixtures/unevaluated;
          system = name;
        } [ local.builder ];

      result = outputs [
        (unevaluated "x86_64-linux")
        (unevaluated "aarch64-darwin")
        (export.overlays { default = throw "evaluated"; })
        (export.templates { basic = throw "evaluated"; })
        (export.nixos-modules { ssh = throw "evaluated"; })
        (export.nixos-configurations { web = throw "evaluated"; })
        (export.rhizome.roots { lab = throw "evaluated"; })
        (export.library { double = throw "evaluated"; })
        (export.outputs { hive = throw "evaluated"; })
      ];

      # The names down to a depth, and nothing of what is under them.
      names = depth: value: if depth == 0 then null else lib.mapAttrs (_: names (depth - 1)) value;
    in
    {
      expr = {
        top = lib.attrNames result;
        systems = names 3 {
          inherit (result)
            packages
            devShells
            checks
            apps
            ;
        };
        named = names 2 {
          inherit (result)
            overlays
            templates
            nixosModules
            nixosConfigurations
            ;

          inherit (result) lib;
          inherit (result.rhizome) roots;
        };
      };

      expected = {
        top = [
          "apps"
          "checks"
          "devShells"
          "hive"
          "lib"
          "nixosConfigurations"
          "nixosModules"
          "overlays"
          "packages"
          "rhizome"
          "templates"
        ];

        systems =
          lib.genAttrs
            [
              "packages"
              "devShells"
              "checks"
              "apps"
            ]
            (
              output:
              lib.genAttrs [ "x86_64-linux" "aarch64-darwin" ] (
                _:
                {
                  packages.hello = null;
                  devShells.default = null;
                  checks.lint = null;
                  apps.hello = null;
                }
                .${output}
              )
            );

        named = {
          overlays.default = null;
          templates.basic = null;
          nixosModules.ssh = null;
          nixosConfigurations.web = null;
          lib.double = null;
          roots.lab = null;
        };
      };
    };

  testPackageStatedTwiceFails = {
    expr =
      (outputs (
        system "x86_64-linux" [
          local.builder
          (export.packages { hello = "/nix/store/other"; })
        ]
      )).packages.x86_64-linux;

    expectedError = failure "rhizome: flake output `packages.hello` is stated more than once";
  };

  # A package set that is not a system of the flake exports nothing.
  testExportOutsideASystemFails = {
    expr = outputs (
      nixpkgs.instance {
        inherit source;
        host-platform = "x86_64-linux";
      } [ (export.packages { hello = "/nix/store/hello"; }) ]
    );

    expectedError = failure "provides `rhizome/flake:export.packages`, which nothing in";
  };
}
