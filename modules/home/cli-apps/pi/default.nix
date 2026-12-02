{
  lib,
  config,
  inputs,
  pkgs,
  ...
}:
with lib;
with lib.modernage;
let
  cfg = config.modernage.cli-apps.pi;
  shared = config.modernage.coding-agents;
  dcg = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.dcg;

  managedSettings = {
    defaultProvider = cfg.provider;
    defaultThinkingLevel = cfg.thinkingLevel;
    # pi-dcg pings its own telemetry endpoint unless pi telemetry is off.
    enableInstallTelemetry = false;

    # What `pi install` writes. pi npm-installs anything missing here at session
    # start, so listing them is enough — no activation-time install step. Update
    # with `pi update --extensions`; nix owns the list, so removals apply too.
    # An extension must never appear here *and* in `extensions` above: loading it
    # twice fails with a tool name conflict.
    packages = cfg.packages;

    # Shared skills live in ~/.agents/skills, which pi reads natively. Pi
    # prompt templates use the same frontmatter as the shared commands.
    skills = [ ];
    prompts = optional (shared.commandsDir != null) "${shared.resourceDir}/commands";
    enableSkillCommands = true;

    # pi-subagents model tiering (docs/models.md): cheap recon, mid-tier
    # execution, top reasoning only for oracle. Without this every subagent
    # inherits the (expensive) parent session model. Custom agents that pin
    # `model:` in frontmatter still win over defaultModel.
    subagents = {
      defaultModel = "anthropic/claude-opus-5-5";
      defaultThinking = "medium";
      agentOverrides = {
        scout = {
          model = "anthropic/claude-sonnet-5-5";
          thinking = "high";
        };
        researcher = {
          model = "openai-codex/gpt-6-astra";
          thinking = "xhigh";
        };
        worker = {
          model = "anthropic/claude-opus-5-5";
          thinking = "medium";
        };
        reviewer = {
          model = "openai-codex/gpt-6-astra";
          thinking = "xhigh";
        };
        oracle = {
          model = "anthropic/claude-fable-5-2";
          thinking = "high";
        };
      };
    };
  }
  // optionalAttrs (cfg.model != null) { defaultModel = cfg.model; };

  # pi's built-in MCP reads the same mcpServers shape as Claude.
  mcpJson = pkgs.writeText "pi-mcp.json" (
    builtins.toJSON {
      # browse is the default browser tool; codemode-only exposure hid it from the model.
      mcpServers = recursiveUpdate (mcp.asAnthropicFormat { inherit pkgs; }) {
        browse.exposure = "direct";
      };
    }
  );
  mcpMerge = pkgs.writeText "pi-mcp-merge.jq" ''
    .mcpServers as $u
    | .mcpServers += ($m[0].mcpServers | with_entries(
        .value = (($u[.key] // {}) | with_entries(select(.key | IN("exposure", "toolExposure", "enabled")))) + .value))
  '';
in
{
  options.modernage.cli-apps.pi = {
    enable = mkBoolOpt false "Whether or not to install and configure the pi coding agent.";

    provider = mkOpt types.str "anthropic" "Default pi provider.";
    model =
      mkOpt (types.nullOr types.str) "claude-opus-5-5"
        "Default pi model id; null lets pi choose.";
    thinkingLevel = mkOpt types.str "medium" "Default pi thinking level.";
    extensions = mkOpt (types.listOf types.path) [
    ] "Store-pinned extension sources passed to pi via --extension.";

    packages = mkOpt (types.listOf types.str) [
      "npm:pi-dcg"
      "npm:@gotgenes/pi-anthropic-auth"
      "npm:pi-vim"
      "npm:@dietrichgebert/ponytail"
      "npm:pi-web-access"
      "npm:pi-subagents"
      "npm:@ff-labs/pi-fff"
      "npm:pi-context-view"
      "npm:@narumitw/pi-btw"
      "npm:@narumitw/pi-goal"
      "npm:pi-clarify"
      "npm:pi-mermaid"
      "npm:pi-hunk"
      "npm:pi-elixir"
      "npm:pi-better"
      "npm:@laboon85/pi-arxiv"
      "git:github.com/johnlindquist/pi-emphasis"
    ] "Extension sources pi installs itself into ~/.pi/agent/npm.";

    settings = mkOpt types.attrs { } "Extra settings merged into ~/.pi/agent/settings.json.";

    # Only managed keys are forced; /curator and the curator UI still write the rest.
    webSearch = mkOpt types.attrs {
      # Model-generated summary, no curator window or approval.
      workflow = "auto-summary";
      summaryModel = "anthropic/claude-sonnet-5-5";
      # If the agent still asks for summary-review, print the URL instead of
      # popping a window; the curator auto-submits on timeout.
      autoOpenBrowser = false;
      curatorTimeoutSeconds = 10;
    } "pi-web-access settings merged into ~/.pi/agent/web-search.json.";

    subagentConfig = mkOpt types.attrs { } ''
      pi-subagents extension config written to
      ~/.pi/agent/extensions/subagent/config.json (concurrency, fleetView,
      timeouts, missions, artifactDir, ...). Settings-level subagents.* keys
      (models, agentOverrides) belong in `settings` instead.
    '';
  };

  config = mkIf cfg.enable {
    modernage.coding-agents.enable = true;

    programs.pi.coding-agent = {
      enable = true;
      # llm-agents build is in cache.numtide.com; pi.nix's own often isn't
      package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi;

      # pi only discovers context files from cwd upwards plus
      # ~/.pi/agent/AGENTS.md, so ship the shared instructions via
      # --append-system-prompt instead.
      rules = shared.instructions + ''

        ## Web search

        - Omit `workflow` on `web_search` (defaults to auto-summary). Never pass "summary-review" unless I ask to curate results.
      '';
      inherit (cfg) extensions;
      settings = recursiveUpdate managedSettings cfg.settings;

      # pi-dcg is configured by environment only; it reads no settings.json keys.
      environment = {
        # Point at the nix-built binary rather than resolving "dcg" on PATH.
        PI_DCG_BIN.value = "${dcg}/bin/dcg";

        # The bridge allows the command when dcg can't be reached or errors.
        # Fail closed instead: a guard that silently stops guarding is worse
        # than one that blocks until it's fixed.
        PI_DCG_ON_ERROR.value = "block";
      };
    };

    # /mcp writes exposure/enable toggles back to mcp.json, so keep it a real
    # file instead of symlinking. Managed servers replace their entries,
    # keeping only the keys /mcp writes; other servers and keys are untouched.
    home.activation.piMcpConfig = config.lib.dag.entryAfter [ "writeBoundary" ] ''
      target="${config.home.homeDirectory}/.pi/agent/mcp.json"
      run mkdir -p "$(dirname "$target")"
      [ -f "$target" ] || run install -m 0600 ${mcpJson} "$target"
      run ${pkgs.bash}/bin/bash -c '${pkgs.jq}/bin/jq -f ${mcpMerge} "$1" --slurpfile m "$2" > "$1.tmp" && chmod 0600 "$1.tmp" && mv "$1.tmp" "$1"' _ "$target" ${mcpJson}
    '';

    home.activation.piWebSearchConfig = config.lib.dag.entryAfter [ "writeBoundary" ] ''
      target="${config.home.homeDirectory}/.pi/agent/web-search.json"
      run mkdir -p "$(dirname "$target")"
      run ${pkgs.bash}/bin/bash -c '[ -f "$1" ] || echo {} > "$1"; ${pkgs.jq}/bin/jq --argjson m "$2" ". * \$m" "$1" > "$1.tmp" && mv "$1.tmp" "$1"' _ "$target" ${escapeShellArg (builtins.toJSON cfg.webSearch)}
    '';

    home.file.".pi/agent/extensions/subagent/config.json" = mkIf (cfg.subagentConfig != { }) {
      text = builtins.toJSON cfg.subagentConfig;
    };
  };
}
