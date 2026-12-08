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
  cfg = config.modernage.cli-apps.gwscli;
  gwscli = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.gwscli;
in
{
  options.modernage.cli-apps.gwscli = {
    enable = mkBoolOpt false "Whether or not to install the Google Workspace CLI.";
  };

  config = mkIf cfg.enable {
    home.packages = [ gwscli ];
  };
}
