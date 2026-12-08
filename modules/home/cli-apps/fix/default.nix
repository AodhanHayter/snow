{
  lib,
  config,
  pkgs,
  inputs,
  ...
}:
with lib;
with lib.modernage;
let
  cfg = config.modernage.cli-apps.fix;
in
{
  options.modernage.cli-apps.fix = {
    enable = mkBoolOpt false "Enable fix, a fast Nix evaluator";
  };

  config = mkIf cfg.enable {
    home.packages = [ inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.fix ];
  };
}
