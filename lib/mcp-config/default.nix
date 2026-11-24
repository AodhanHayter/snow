# Shared MCP servers, rendered per agent format.
{ lib, ... }:

with lib;
let
  servers = pkgs: {
    nixos.command = "${pkgs.mcp-nixos}/bin/mcp-nixos";
    browse = {
      command = "${pkgs.modernage.browse}/bin/browse";
      args = [ "mcp" ];
    };
  };
in
{
  mcp = {
    # Claude/pi `mcpServers` shape.
    asAnthropicFormat = { pkgs }: servers pkgs;

    # Codex only accepts these keys under [mcp_servers.<name>].
    asCodexFormat =
      { pkgs }:
      mapAttrs (
        _: server:
        {
          inherit (server) command;
          args = server.args or [ ];
        }
        // optionalAttrs (server ? env) { inherit (server) env; }
      ) (servers pkgs);

    # Autolith's native mcp.sexp. JSON string escaping is valid Lisp for these values.
    asAutolithFormat =
      { pkgs }:
      let
        str = builtins.toJSON;
        server =
          name: s:
          # shortcut: Autolith only maps env from its own env (:environment), no literals; add when needed.
          assert !(s ? env);
          "(:name ${str name} :transport (:type :stdio :command ${str s.command} :arguments (${
            concatMapStringsSep " " str (s.args or [ ])
          })))";
      in
      "(:version 1\n :servers\n (${concatStringsSep "\n  " (mapAttrsToList server (servers pkgs))}))\n";
  };
}
