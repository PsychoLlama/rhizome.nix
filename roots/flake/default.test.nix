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
      (export.library { answer = 42; })
      (export.library { double = 2; })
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
      rhizome.roots.lab = { };
      templates.basic = {
        description = "A start";
        path = /templates/basic;
      };
      lib = {
        answer = 42;
        double = 2;
      };
    };
  };

  # Nothing was exported, so the flake returns nothing.
  testOutputNothingExportsToIsLeftOut = {
    expr = outputs [ ];
    expected = { };
  };

  testOtherOutputsAreStatedByName = {
    expr = outputs [
      (export.outputs { hive.web = "machine"; })
      (export.outputs { secrets.web = "key"; })
    ];

    expected = {
      hive.web = "machine";
      secrets.web = "key";
    };
  };

  # A name is stated whole. Two statements do not merge under it.
  testOtherOutputStatedTwiceFails = {
    expr = outputs [
      (export.outputs { secrets.web = "key"; })
      (export.outputs { secrets.db = "key"; })
    ];

    expectedError = failure "rhizome: flake output `secrets` is stated more than once, in ";
  };

  testLibNameStatedTwiceFails = {
    expr = outputs [
      (export.library { double = 1; })
      (export.library { double = 2; })
    ];

    expectedError = failure "rhizome: flake output `lib.double` is stated more than once, in ";
  };

  testOtherOutputWithACollectionFails = {
    expr = outputs [ (export.outputs { nixosConfigurations.web = machine "web"; }) ];

    expectedError = failure "rhizome: flake output `nixosConfigurations` is stated as `flake.export.outputs`, in .*It has a collection of its own: `flake.export.nixos-configurations`";
  };

  testNameStatedTwiceFails = {
    expr = outputs [
      (export.rhizome.roots { lab = { }; })
      (export.rhizome.roots { lab = { }; })
    ];

    expectedError = failure "rhizome: flake output `rhizome.roots.lab` is stated more than once";
  };

  testOutputsCannotBeStated = {
    expr = outputs [ (flake.outputs { }) ];
    expectedError = failure "rhizome";
  };
}
