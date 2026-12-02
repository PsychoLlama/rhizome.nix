{
  lib,
  rhizome,
  roots,
  ...
}:

let
  inherit (roots) flake;
  inherit (flake) export;

  outputs = tree: (rhizome.eval { name = "root"; } tree).collect flake.outputs;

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
  testEvaluationIsExportedByName = {
    expr =
      let
        tree = rhizome.eval { name = "root"; } [
          (export.overlays { first = final: prev: { }; })
          (export.rhizome.evaluations { root = tree; })
        ];

        exported = (tree.collect flake.outputs).rhizome.evaluations;
      in
      {
        names = lib.attrNames exported;
        result = lib.attrNames exported.root;
        overlays = lib.attrNames (exported.root.collect export.overlays);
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
      (export.rhizome.evaluations { root = { }; })
      (export.rhizome.evaluations { root = { }; })
    ];

    expectedError = failure "rhizome: flake output `rhizome.evaluations.root` is stated more than once";
  };

  testOutputsHoldWhatWasExportedByName = {
    # Functions do not compare, so the overlays are told by name.
    expr = (result: result // { overlays = lib.attrNames result.overlays; }) (outputs [
      (export.overlays { first = final: prev: { }; })
      (export.nixos-configurations { web = machine "web"; })
      (export.nixos-configurations { db = machine "db"; })
      (export.darwin-configurations { mac = machine "mac"; })
      (export.home-configurations { ada = home "ada"; })
      (export.nixos-modules { ssh = ./ssh.nix; })
      (export.darwin-modules { dock = { }; })
      (export.home-modules { git = { }; })
      (export.rhizome.roots { lab = { }; })
      (export.templates {
        basic = {
          description = "A start";
          path = /templates/basic;
        };
      })
      (export.outputs { lib.answer = 42; })
    ]);

    expected = {
      overlays = [ "first" ];
      nixosConfigurations = {
        web = machine "web";
        db = machine "db";
      };
      darwinConfigurations.mac = machine "mac";
      homeConfigurations.ada = home "ada";
      nixosModules.ssh = ./ssh.nix;
      darwinModules.dock = { };
      homeModules.git = { };
      rhizome = {
        roots.lab = { };
        evaluations = { };
      };
      templates.basic = {
        description = "A start";
        path = /templates/basic;
      };
      lib.answer = 42;
    };
  };

  testOutputsMergeAcrossStatements = {
    expr =
      lib.getAttrs
        [
          "packages"
          "formatter"
        ]
        (outputs [
          (export.outputs { packages.x86_64-linux.one = package "one"; })
          (export.outputs { packages.x86_64-linux.two = package "two"; })
          (export.outputs { packages.aarch64-linux.one = package "one"; })
          (export.outputs { formatter.x86_64-linux = package "fmt"; })
        ]);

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
      (export.outputs { packages.x86_64-linux.one = package "one"; })
      (export.outputs { packages.x86_64-linux.one = package "one"; })
    ];

    expectedError = failure "rhizome: flake output `packages.x86_64-linux.one` is stated more than once, in ";
  };

  # A configuration is an attrset, and still not something to merge into.
  testConfigurationStatedTwiceFails = {
    expr = outputs [
      (export.outputs { nixosConfigurations.web = machine "web"; })
      (export.outputs { nixosConfigurations.web = machine "web"; })
    ];

    expectedError = failure "rhizome: flake output `nixosConfigurations.web` is stated more than once";
  };

  testNameStatedTwiceFails = {
    expr = outputs [
      (export.rhizome.roots { lab = { }; })
      (export.rhizome.roots { lab = { }; })
    ];

    expectedError = failure "rhizome: flake output `rhizome.roots.lab` is stated more than once";
  };

  # Each collection is combined alone, so the collections are what is named.
  testNameStatedThroughTwoCollectionsFails = {
    expr =
      (outputs [
        (export.outputs { nixosConfigurations.web = machine "web"; })
        (export.nixos-configurations { web = machine "web"; })
      ]).nixosConfigurations.web;

    expectedError = failure "rhizome: flake output `nixosConfigurations.web` is stated more than once, in `flake.export.outputs` and `flake.export.nixos-configurations`";
  };

  testOutputsCannotBeStated = {
    expr = outputs [ (flake.outputs { }) ];
    expectedError = failure "rhizome";
  };
}
