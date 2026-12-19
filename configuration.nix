{
  config,
  system,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ./services
  ];

  nixpkgs.hostPlatform = system;

  # Boot
  boot.kernelPackages = pkgs.linuxPackages_latest;

  boot.loader.grub = {
    enable = true;
    device = "/dev/sda";
    configurationLimit = 5;
  };

  # Network
  networking.hostName = "nixer";

  networking.useDHCP = false;
  networking.useNetworkd = true;

  systemd.network.enable = true;
  systemd.network.networks."30-wan" = {
    matchConfig.Name = "enp1s0";
    networkConfig.DHCP = "ipv4";
    address = [
      "2a01:4f8:c013:6a1b::/64"
    ];
    routes = [
      { Gateway = "fe80::1"; }
    ];
  };

  networking.firewall.allowedTCPPorts = [
    22
    2222
    80
    443
  ];

  networking.hosts = {
    "127.0.0.1" = [ "git.drobnic.dev" ];
  };

  # Time zone, internationalization
  time.timeZone = "Europe/Ljubljana";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  environment.enableAllTerminfo = true;

  # System packages
  environment.systemPackages = with pkgs; [
    neovim
    btop
    git
    age
    jujutsu
  ];

  # SSH Server
  services.openssh = {
    enable = true;
    ports = [ 2222 ];
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # Access
  users.users.vidd = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG3JJSmRVfyqTvgitvB3yqnf9lf1oQP6N9OBmiJK5HCQ"
    ];
  };

  security.sudo.wheelNeedsPassword = true;

  # sops-nix creates ~/.ssh as root when placing the key below, which leaves it
  # unwritable for the user. Force ownership of it
  systemd.tmpfiles.rules = [
    "d ${config.users.users.vidd.home}/.ssh 0700 ${config.users.users.vidd.name} ${config.users.users.vidd.group} -"
  ];

  sops.secrets."vidd-ssh-key" = {
    sopsFile = ./secrets/ssh_key;
    format = "binary";

    path = "${config.users.users.vidd.home}/.ssh/id_ed25519";
    mode = "0400";
    owner = config.users.users.vidd.name;
    group = config.users.users.vidd.group;
  };

  # Sops
  # Post-quantum age key, generated manually with `age-keygen -pq`.
  sops.age.keyFile = "/var/lib/sops-nix/key.txt";
  sops.age.sshKeyPaths = [ ];
  sops.gnupg.sshKeyPaths = [ ];

  # Virtualisation
  virtualisation = {
    containers.enable = true;
    podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
    };

    oci-containers.backend = "podman";
  };

  # Nix config
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  nix.settings.trusted-users = [
    "root"
    "vidd"
  ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # NOTE: Don't change without checking output diff
  system.stateVersion = "26.11";
}
