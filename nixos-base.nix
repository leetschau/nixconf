{ config, pkgs, ... }:

{
  time.timeZone = "Asia/Shanghai";

  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "zh_CN.UTF-8";
    LC_IDENTIFICATION = "zh_CN.UTF-8";
    LC_MEASUREMENT = "zh_CN.UTF-8";
    LC_MONETARY = "zh_CN.UTF-8";
    LC_NAME = "zh_CN.UTF-8";
    LC_NUMERIC = "zh_CN.UTF-8";
    LC_PAPER = "zh_CN.UTF-8";
    LC_TELEPHONE = "zh_CN.UTF-8";
    LC_TIME = "zh_CN.UTF-8";
  };

  users.users.leo = {
    isNormalUser = true;
    description = "Leo";
    shell = pkgs.fish;
    extraGroups = [ "networkmanager" "wheel" ];
  };

  security.sudo.extraRules = [
    {
      users = [ "leo" ];
      commands = [
        {
          command = "ALL";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  programs.fish.enable = true;

  services.zerotierone = {
    enable = true;
    joinNetworks = [ "a0cbf4b62af9b50f" ];
  };

  # ---- 内存耗尽保护（2026-12-28 事故：micromamba 求解器吃满 32 GB，整机假死两次）----
  # 无 swap 时某进程吃满内存后，内核只会反复回收文件页（包括 sshd/journald 的代码页），
  # 永远不触发 OOM killer，整机在机械盘上抖动假死。
  #
  # 1) zram swap：让内核 OOM 路径可判定，并给 earlyoom 一个正常的触发条件。
  #    memoryPercent 是"未压缩容量"（32 GB 机器 → 8 GB），zstd 实际占用约为其 1/3。
  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  # zram 无寻道：禁用 swap 预读；更倾向把冷的匿名页换出到 zram 而不是驱逐文件缓存
  boot.kernel.sysctl = {
    "vm.page-cluster" = 0;
    "vm.swappiness" = 180;
  };

  # 2) earlyoom：内存与 swap 剩余同时 <10% 时 SIGTERM 最大进程（<5% 时 SIGKILL）。
  #    上游 unit 自带 mlockall / Nice=-20 / OOMScoreAdjust=-100，能在抖动中存活。
  #    --prefer：给求解器类进程 +300 oom_score，无论谁最大都优先被杀。
  services.earlyoom = {
    enable = true;
    extraArgs = [
      "--prefer"
      "(\\.mamba-wrapped|micromamba)$"
    ];
  };

  # 3) 关闭 systemd-oomd：默认启用但未监控任何 slice，两次事故中均未出手；与 earlyoom 语义冲突。
  systemd.oomd.enable = false;

  environment.systemPackages = with pkgs; [
    curl
    fish
    git
    home-manager
    htop
    neovim
    tree
    unzip
    vim
    wget
  ];

  fonts.packages = with pkgs; [
    noto-fonts-cjk-sans
  ];

  fonts.fontconfig.defaultFonts = {
    sansSerif = [ "Noto Sans" "Noto Sans CJK SC" ];
    monospace = [ "Hack" "Noto Sans Mono CJK SC" ];
  };
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    substituters = [ "https://cache.nixos.org" ];
    auto-optimise-store = true;
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  system.stateVersion = "25.11"; 
}
