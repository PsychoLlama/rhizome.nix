{ lib, rhizome, ... }:

let
  address = import ../address.nix { inherit lib; };

  inherit (rhizome) render;

  step = name: {
    address = address.local name;
    label = null;
  };

  route = fact: from: to: {
    fact = {
      address = address.local fact;
      name = fact;
    };
    from = map step from;
    to = map step to;
    single = false;
  };
in

{
  testTextIsOneLinePerRoute = {
    expr = render.text [
      (route "message" [ "root" "sender" ] [ "root" "receiver" ])
      (route "message" [ "root" "sender" ] [ "root" "receiver" ])
      (route "report" [ "root" "receiver" ] [ "root" ])
    ];

    expected = [
      "message: root > sender -> root > receiver"
      "report: root > receiver -> root"
    ];
  };

  # A label tells instances apart, and a module's path is part of the name.
  testStepsShowTheirModuleAndLabel = {
    expr = render.text [
      (
        route "name" [ "root" ] [ "root" ]
        // {
          from = [
            (step "root")
            {
              address = {
                namespace = "lab";
                path = [
                  "platform"
                  "host"
                ];
                name = "instance";
              };
              label = "nas-001";
            }
          ];
        }
      )
    ];

    expected = [ "name: root > platform.host.instance[nas-001] -> root" ];
  };
}
