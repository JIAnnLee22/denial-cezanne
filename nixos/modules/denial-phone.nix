{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.denial-phone;
in
{
  options.services.denial-phone = {
    enable = lib.mkEnableOption "Denial phone session";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = if pkgs.stdenv.hostPlatform.isAarch64 then
        pkgs.callPackage ../packages/denial-aarch64.nix { }
      else
        null;
      defaultText = lib.literalExpression "pkgs.callPackage ./packages/denial-aarch64.nix { } (aarch64-linux)";
      example = lib.literalExpression "pkgs.denial";
      description = ''
        Denial package providing bin/denial-session and the Flutter bundle.
        On aarch64-linux this defaults to the official Denial aarch64 release
        packaged by nixos/packages/denial-aarch64.nix; on other platforms set
        an appropriate Denial package (upstream Denial's flake currently
        supports x86_64-linux only).
      '';
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "alarm";
      description = "User that runs the Denial phone session.";
    };
    group = lib.mkOption {
      type = lib.types.str;
      default = "alarm";
      description = "Primary group of the Denial session user.";
    };
    uid = lib.mkOption {
      type = lib.types.int;
      default = 1000;
      description = "UID for the created Denial session user.";
    };
    gid = lib.mkOption {
      type = lib.types.int;
      default = 1000;
      description = "GID for the created Denial session group.";
    };
    createUser = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Create the session user/group automatically.";
    };
    extraGroups = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "video"
        "render"
        "input"
        "audio"
        "wheel"
      ];
      description = "Supplementary groups for the Denial session user.";
    };
    authorizedKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Optional SSH public keys for the session user (debugging).";
    };

    apps = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = if pkgs.stdenv.hostPlatform.isAarch64 then [
        (pkgs.callPackage ../packages/denial-apps.nix { })
        (pkgs.callPackage ../packages/vector5.nix { })
      ] else [ ];
      defaultText = lib.literalExpression
        "[ (pkgs.callPackage ../packages/denial-apps.nix { }) ] on aarch64-linux, [] otherwise";
      description = ''
        Denial companion app packages (desktop entries, icons, user units and
        D-Bus services) installed alongside the phone session.
      '';
    };

    drmDevice = lib.mkOption {
      type = lib.types.str;
      default = "/dev/dri/card0";
      description = "KMS display device passed to Denial (mediatek-drm).";
    };
    renderDevice = lib.mkOption {
      type = lib.types.str;
      default = "/dev/dri/renderD128";
      description = "Render node passed to Denial (panfrost / Mali-G77).";
    };
    shellProfile = lib.mkOption {
      type = lib.types.enum [
        "mobile"
        "desktop"
      ];
      default = "mobile";
      description = "Denial shell profile.";
    };
    displayWait = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 30;
      description = "Seconds denial-session waits for DRM connectors.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      warnings = lib.optional (cfg.package == null) ''
        services.denial-phone.package is null; the Denial graphical session
        service will not be enabled until an aarch64 Denial package is supplied.
      '';

      environment.etc."denial/session.conf".text = ''
        # Managed by the denial-cezanne NixOS module.
        DENIAL_DRM_DEVICE=${cfg.drmDevice}
        DENIAL_RENDER_DEVICE=${cfg.renderDevice}
        DENIAL_SHELL_PROFILE=${cfg.shellProfile}
        DENIAL_DISPLAY_WAIT=${toString cfg.displayWait}
      '';

      security.polkit.enable = lib.mkDefault true;
      security.rtkit.enable = lib.mkDefault true;
      hardware.graphics.enable = lib.mkDefault true;
      programs.xwayland.enable = lib.mkDefault true;
      fonts.packages = lib.mkDefault [ pkgs.source-han-sans ];
      xdg.portal.enable = lib.mkDefault true;
    }

    (lib.mkIf (cfg.package != null) {
      services.dbus.packages = [ cfg.package ] ++ cfg.apps;
      systemd.packages = [ cfg.package ] ++ cfg.apps;
      environment.systemPackages = [ cfg.package ] ++ cfg.apps;
      xdg.portal.extraPortals = [
        cfg.package
        pkgs.xdg-desktop-portal-gtk
      ];
      xdg.portal.config.denial = {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.Settings" = [
          "denial"
          "gtk"
        ];
        "org.freedesktop.impl.portal.Access" = [
          "denial"
          "gtk"
        ];
        "org.freedesktop.impl.portal.AppChooser" = [
          "denial"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [
          "denial"
          "gtk"
        ];
        "org.freedesktop.impl.portal.RemoteDesktop" = "denial";
        "org.freedesktop.impl.portal.Inhibit" = "denial";
      };
    })

    (lib.mkIf cfg.createUser {
      users.groups.${cfg.group} = {
        gid = cfg.gid;
      };
      users.users.${cfg.user} = {
        isNormalUser = true;
        uid = cfg.uid;
        group = cfg.group;
        extraGroups = cfg.extraGroups;
        home = "/home/${cfg.user}";
        createHome = true;
        openssh.authorizedKeys.keys = cfg.authorizedKeys;
      };
    })

    (lib.mkIf (cfg.package != null) {
      systemd.services.denial = {
        description = "Denial phone session";
        wantedBy = [ "multi-user.target" ];
        conflicts = [ "getty@tty1.service" ];
        after = [
          "systemd-logind.service"
          "systemd-user-sessions.service"
          "dbus.service"
          "systemd-udev-trigger.service"
          "getty@tty1.service"
        ];
        path = [
          pkgs.systemd
          pkgs.xwayland
          pkgs.polkit
          pkgs.coreutils
          pkgs.util-linux
        ];
        serviceConfig = {
          Type = "simple";
          User = cfg.user;
          Group = cfg.group;
          SupplementaryGroups = cfg.extraGroups;
          PAMName = "login";
          TTYPath = "/dev/tty1";
          TTYReset = "yes";
          TTYVHangup = "yes";
          TTYVTDisallocate = "yes";
          StandardInput = "tty-fail";
          StandardOutput = "journal";
          StandardError = "journal";
          UtmpIdentifier = "tty1";
          UtmpMode = "user";
          WorkingDirectory = "/home/${cfg.user}";
          Environment = [
            "XDG_SESSION_TYPE=wayland"
            "XDG_SESSION_CLASS=user"
            "XDG_SESSION_DESKTOP=Denial"
            "XDG_CURRENT_DESKTOP=Denial"
            "TERMINAL=kitty"
            "LIBSEAT_BACKEND=logind"
            "DENIAL_SHELL_PROFILE=${cfg.shellProfile}"
            "XDG_DATA_DIRS=/run/current-system/sw/share:/run/opengl-driver/share"
            "DENIAL_CPU_PLACEMENT=1"
            "DENIAL_UI_CPU_MIN=1024"
            "DENIAL_RENDER_AHEAD=1"
            "DENIAL_GPU_CACHE_DIR=/var/cache/denial"
            "XDG_RUNTIME_DIR=/run/user/${toString cfg.uid}"
            "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${toString cfg.uid}/bus"
          ];
          CacheDirectory = "denial";
          CacheDirectoryMode = "0700";
          ExecStart = "${cfg.package}/bin/denial-session";
          AmbientCapabilities = [ "CAP_SYS_NICE" ];
          LimitRTPRIO = 10;
          Restart = "on-failure";
          RestartSec = "3s";
          TimeoutStopSec = "15s";
        };
      };
    })
  ]);
}
