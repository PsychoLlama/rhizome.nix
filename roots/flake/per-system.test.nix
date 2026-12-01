{ rhizome, roots, ... }:

let
  inherit (roots) flake nixpkgs;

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
          # States a package and a shell made from the system's set.
          builder = define.component {
            uses.pkgs = nixpkgs.pkgs;

            provides =
              { pkgs }:
              [
                (flake.per-system.package { hello = "/nix/store/hello-${pkgs.system}"; })
                (flake.per-system.dev-shell { default = "/nix/store/shell-${pkgs.system}"; })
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

  outputs = tree: (rhizome.eval { name = "root"; } tree).collect flake.output;
in

{
  testEachSystemOffersItsOwn = {
    expr = outputs [
      (system "x86_64-linux" [ local.builder ])
      (system "aarch64-darwin" [ local.builder ])
    ];

    expected = {
      packages = {
        x86_64-linux.hello = "/nix/store/hello-x86_64-linux";
        aarch64-darwin.hello = "/nix/store/hello-aarch64-darwin";
      };
      devShells = {
        x86_64-linux.default = "/nix/store/shell-x86_64-linux";
        aarch64-darwin.default = "/nix/store/shell-aarch64-darwin";
      };
    };
  };

  testPackageStatedTwiceFails = {
    expr = outputs (
      system "x86_64-linux" [
        local.builder
        (flake.per-system.package { hello = "/nix/store/other"; })
      ]
    );

    expectedError = {
      type = "ThrownError";
      msg = "rhizome: flake output `packages.hello` is stated more than once";
    };
  };
}
