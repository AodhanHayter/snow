{
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with lib.modernage;
let
  cfg = config.modernage.cli-apps.grok;
in
{
  options.modernage.cli-apps.grok = {
    enable = mkBoolOpt false "Whether or not to install grok.";
  };

  config = mkIf cfg.enable {
    home.packages = with pkgs; [ grok ];
    # grok package ships no completions; generate them at build time.
    xdg.configFile."fish/completions/grok.fish".source =
      pkgs.runCommand "grok.fish" { }
        "HOME=$TMPDIR ${pkgs.grok}/bin/grok completions fish > $out";
  };
}
