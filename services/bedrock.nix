{
  config,
  lib,
  pkgs,
  ...
}:
let
  stateDir = "/var/lib/bedrock";
  port = 8005;
  domain = "notes.drobnic.dev";

  environment = {
    DATABASE_URL = "file:${stateDir}/bedrock.db";
    ORIGIN = "https://${domain}";
  };

  # Runs the CLI with the same env as the service. Shadows the package's own binary.
  createUser = pkgs.writeShellScriptBin "bedrock-create-user" ''
    set -a
    source ${config.sops.secrets."bedrock.env".path}
    set +a
    export DATABASE_URL=${lib.escapeShellArg environment.DATABASE_URL}
    export ORIGIN=${lib.escapeShellArg environment.ORIGIN}
    exec ${pkgs.bedrock}/bin/bedrock-create-user "$@"
  '';
in
{
  users.groups.bedrock = { };
  users.users.bedrock = {
    isNormalUser = true;
    home = stateDir;
    group = "bedrock";

    packages = [
      (lib.hiPrio createUser)
      pkgs.bedrock
      pkgs.sqlite
    ];
  };

  sops.secrets."bedrock.env" = {
    sopsFile = ../secrets/bedrock.env;
    format = "dotenv";

    owner = "bedrock";
    group = "bedrock";
    mode = "0400";
  };

  systemd.services.bedrock-migrate = {
    description = "Run bedrock migrations";
    requiredBy = [ "bedrock.service" ];
    before = [ "bedrock.service" ];

    inherit environment;

    serviceConfig = {
      Type = "oneshot";
      User = "bedrock";
      Group = "bedrock";
      WorkingDirectory = stateDir;
      EnvironmentFile = config.sops.secrets."bedrock.env".path;

      ExecStart = "${pkgs.bedrock}/bin/bedrock-migrate";

      Restart = "on-failure";
      RestartSec = 5;

      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

  systemd.services.bedrock = {
    description = "Bedrock notes service";
    wantedBy = [ "multi-user.target" ];

    requires = [ "bedrock-migrate.service" ];
    after = [
      "network.target"
      "bedrock-migrate.service"
    ];

    environment = environment // {
      PORT = builtins.toString port;
    };

    serviceConfig = {
      User = "bedrock";
      Group = "bedrock";
      WorkingDirectory = stateDir;
      EnvironmentFile = config.sops.secrets."bedrock.env".path;

      ExecStart = "${pkgs.bedrock}/bin/bedrock";

      Restart = "on-failure";
      RestartSec = 5;

      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

  services.caddy.virtualHosts.${domain}.extraConfig = ''
    encode zstd gzip
    reverse_proxy * :${builtins.toString port}
  '';
}
