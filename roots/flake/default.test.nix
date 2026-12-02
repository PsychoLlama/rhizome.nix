{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) flake;

  outputs = tree: (rhizome.eval { name = "root"; } tree).collect flake.output;

  failure = msg: {
    type = "ThrownError";
    inherit msg;
  };

  # Stands in for a derivation.
  package = name: {
    type = "derivation";
    inherit name;
    outPath = "/nix/store/${name}";
  };

  # Stands in for what `lib.nixosSystem` returns.
  machine = name: {
    _type = "configuration";
    inherit name;
  };

  # Stands in for what Home Manager's `homeManagerConfiguration` returns.
  home = name: { activationPackage = package name; };
in

{
  # A tree states what evaluating it returned, itself included.
  testEvaluationIsOfferedByName = {
    expr =
      let
        tree = rhizome.eval { name = "root"; } [
          flake.unit
          (flake.overlay { first = final: prev: { }; })
          (flake.evaluation { root = tree; })
        ];

        offered = (tree.collect flake.output).rhizome.evaluations;
      in
      {
        names = lib.attrNames offered;
        result = lib.attrNames offered.root;
        overlays = lib.attrNames (offered.root.collect flake.overlay);
      };

    expected = {
      names = [ "root" ];

      result = [
        "collect"
        "routes"
      ];

      overlays = [ "first" ];
    };
  };

  testEvaluationIsStatedOnce = {
    expr = outputs [
      flake.unit
      (flake.evaluation { root = { }; })
      (flake.evaluation { root = { }; })
    ];

    expectedError = failure "rhizome: flake output `rhizome.evaluations.root` is stated more than once";
  };

  testComponentOffersWhatWasStatedByName = {
    # Functions do not compare, so the overlays are told by name.
    expr = (result: result // { overlays = lib.attrNames result.overlays; }) (outputs [
      flake.unit
      (flake.overlay { first = final: prev: { }; })
      (flake.nixos-configuration { web = machine "web"; })
      (flake.nixos-configuration { db = machine "db"; })
      (flake.darwin-configuration { mac = machine "mac"; })
      (flake.home-configuration { ada = home "ada"; })
      (flake.root { lab = { }; })
      (flake.template {
        basic = {
          description = "A start";
          path = /templates/basic;
        };
      })
    ]);

    expected = {
      overlays = [ "first" ];
      nixosConfigurations = {
        web = machine "web";
        db = machine "db";
      };
      darwinConfigurations.mac = machine "mac";
      homeConfigurations.ada = home "ada";
      rhizome = {
        roots.lab = { };
        evaluations = { };
      };
      templates.basic = {
        description = "A start";
        path = /templates/basic;
      };
    };
  };

  testOutputsMergeAcrossStatements = {
    expr = outputs [
      (flake.output { packages.x86_64-linux.one = package "one"; })
      (flake.output { packages.x86_64-linux.two = package "two"; })
      (flake.output { packages.aarch64-linux.one = package "one"; })
      (flake.output { formatter.x86_64-linux = package "fmt"; })
    ];

    expected = {
      packages = {
        x86_64-linux = {
          one = package "one";
          two = package "two";
        };
        aarch64-linux.one = package "one";
      };
      formatter.x86_64-linux = package "fmt";
    };
  };

  testOutputStatedTwiceFails = {
    expr = outputs [
      (flake.output { packages.x86_64-linux.one = package "one"; })
      (flake.output { packages.x86_64-linux.one = package "one"; })
    ];

    expectedError = failure "rhizome: flake output `packages.x86_64-linux.one` is stated more than once, in ";
  };

  # A configuration is an attrset, and still not something to merge into.
  testConfigurationStatedTwiceFails = {
    expr = outputs [
      (flake.output { nixosConfigurations.web = machine "web"; })
      (flake.output { nixosConfigurations.web = machine "web"; })
    ];

    expectedError = failure "rhizome: flake output `nixosConfigurations.web` is stated more than once";
  };

  testNameStatedTwiceFails = {
    expr = outputs [
      flake.unit
      (flake.root { lab = { }; })
      (flake.root { lab = { }; })
    ];

    expectedError = failure "rhizome: flake output `rhizome.roots.lab` is stated more than once";
  };
}
