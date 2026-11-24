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
  cfg = config.modernage.cli-apps.autolith;
  # Autolith rejects skill symlinks that resolve outside its roots, so the
  # /nix/store links in ~/.agents/skills are skipped; give it a real copy.
  skills = pkgs.runCommand "autolith-skills" { } ''
    cp -rL ${pkgs.linkFarm "agent-skills" config.modernage.coding-agents.skills.resolved} $out
  '';
in
{
  options.modernage.cli-apps.autolith = {
    enable = mkBoolOpt false "Whether or not to install autolith.";
  };

  config = mkIf cfg.enable {
    home.packages = [ inputs.autolith.packages.${pkgs.stdenv.hostPlatform.system}.autolith ];

    modernage.coding-agents.enable = true;

    # Overrides autolith's 272k default (and per-model metadata) for every model.
    home.sessionVariables.AUTOLITH_CONTEXT_WINDOW = "500000";

    xdg.configFile."autolith/init.lisp".text = ''
      (setf (config :extra-skill-roots) '("${skills}/"))
    '';

    xdg.configFile."autolith/mcp.sexp".text = mcp.asAutolithFormat { inherit pkgs; };
  };
}
