{ lib, ... }:

with lib;
let
  marketplaceModule = types.submodule {
    options = {
      source = mkOption {
        type = types.submodule {
          options = {
            type = mkOption {
              type = types.enum [
                "github"
                "git"
                "local"
              ];
              default = "github";
              description = "Marketplace source type.";
            };
            url = mkOption {
              type = types.str;
              default = "";
              description = "Marketplace source URL or path.";
            };
          };
        };
        description = "Marketplace source configuration.";
      };
      flakeInput = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Nix-managed marketplace source.";
      };
    };
  };

  skillSourceModule = types.submodule {
    options = {
      src = mkOption {
        type = types.path;
        description = "Path containing skill folders.";
      };
      subdir = mkOption {
        type = types.str;
        default = "";
        description = "Subdir within src holding skill folders.";
      };
      names = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Skill folder names to symlink.";
      };
    };
  };

  getMarketplaceName = name: last (splitString "/" name);

  commonPlugins = [
    "frontend-design"
  ];

  mkEnabled =
    plugins: marketplace:
    listToAttrs (
      map (plugin: {
        name = "${plugin}@${marketplace}";
        value = true;
      }) plugins
    );
in
{
  agentConfig = rec {
    inherit
      marketplaceModule
      skillSourceModule
      getMarketplaceName
      commonPlugins
      mkEnabled
      ;

    # Bash PreToolUse hooks shared by agents that use the claude hook schema.
    mkBashGuardHooks =
      guards:
      optional guards.dcg.enable {
        type = "command";
        command = guards.dcg.command;
      };

    mkClaudeExtraKnownMarketplaces =
      marketplaces:
      mapAttrs' (
        name: m:
        nameValuePair (getMarketplaceName name) {
          source = {
            source = if m.source.type == "github" then "github" else m.source.type;
            repo = m.source.url;
          };
        }
      ) marketplaces;

    mkClaudeMarketplaceSymlinks =
      marketplaces:
      mapAttrs' (
        name: marketplace:
        nameValuePair ".claude/plugins/marketplaces/${getMarketplaceName name}" {
          source = marketplace.flakeInput;
          force = true;
        }
      ) (filterAttrs (_: m: m.flakeInput != null) marketplaces);

    mkCodexMarketplaces =
      marketplaces:
      mapAttrs' (
        name: m:
        nameValuePair (getMarketplaceName name) {
          source_type =
            if m.flakeInput != null then
              "local"
            else if m.source.type == "github" then
              "git"
            else
              m.source.type;
          source =
            if m.flakeInput != null then
              toString m.flakeInput
            else if m.source.type == "github" then
              "https://github.com/${m.source.url}.git"
            else
              m.source.url;
        }
      ) marketplaces;

    # Flatten skill collections into name -> directory.
    mkSkillLinks =
      sources:
      foldl' (
        acc: sourceName:
        let
          s = sources.${sourceName};
          prefix = if s.subdir == "" then "" else "${s.subdir}/";
        in
        acc
        // listToAttrs (
          map (skillName: {
            name = skillName;
            value =
              let
                path = "${s.src}/${prefix}${skillName}";
              in
              lib.throwIfNot (builtins.pathExists path)
                "skill '${skillName}' missing from source '${sourceName}' (${prefix})"
                path;
          }) s.names
        )
      ) { } (attrNames sources);

    # Mirror flattened skills into an agent's skills directory.
    mkSkillFiles =
      root: skills: mapAttrs' (name: src: nameValuePair "${root}/${name}" { source = src; }) skills;
  };
}
