{
  options,
  config,
  lib,
  pkgs,
  ...
}:
with lib;
with lib.modernage;
let
  cfg = config.modernage.hardware.audio;
in
{
  options.modernage.hardware.audio = with types; {
    enable = mkBoolOpt false "Whether or not to enable audio.";
  };

  config = mkIf cfg.enable {
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };
    # jack.enable deprecated in 26.11; run JACK apps via `pw-jack <app>`
    environment.systemPackages = [ pkgs.pipewire.jack ];
  };
}
