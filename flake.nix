{
  description = "Android Studio + Android SDK (emulator + system images) + FHS env for Flutter/Gradle";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      git-hooks,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
            android_sdk.accept_license = true;
          };
        };

        androidStudio = pkgs.androidStudioPackages.stable;

        androidPkgs = pkgs.androidenv.composeAndroidPackages {
          platformVersions = [
            "36"
            "35"
          ];
          buildToolsVersions = [
            "36.0.0"
            "35.0.0"
          ];
          cmakeVersions = [ "3.22.1" ];
          includeEmulator = true;
          emulatorVersion = "35.3.11";
          includeSystemImages = true;
          systemImageTypes = [ "google_apis_playstore" ];
          abiVersions = [ "x86_64" ];
          includeNDK = true;
          ndkVersions = [ "28.2.13676358" ];
          includeSources = false;
          extraLicenses = [
            "android-googletv-license"
            "android-sdk-arm-dbt-license"
            "android-sdk-preview-license"
            "google-gdk-license"
            "intel-android-extra-license"
            "intel-android-sysimage-license"
            "mips-android-sysimage-license"
          ];
        };

        androidSdk = androidPkgs.androidsdk;
        androidSdkRoot = "${androidSdk}/libexec/android-sdk";

        preCommit = git-hooks.lib.${system}.run {
          src = ./.;
          # Branches from before these hooks track a .pre-commit-config.yaml that the shared hooks must not run.
          configPath = ".git-hooks.yaml";
          hooks = {
            actionlint.enable = true;
            commitizen.enable = true;
            nixfmt.enable = true;
            ripsecrets.enable = true;
            dart-format = {
              enable = true;
              # Without package_config.json, dart format assumes the newest language version and reformats every file.
              entry = "${pkgs.dart}/bin/dart format --language-version=3.0 --output=none --set-exit-if-changed";
            };
          };
        };

      in
      {
        checks.pre-commit = preCommit;

        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            jdk17
            gradle
            flutter
            git
            just
            unzip
            zip
            androidStudio
            androidSdk
            # Emulator dependencies
            mesa
            libGL
            vulkan-loader
            xorg.libX11
            xorg.libXcursor
            xorg.libXrandr
            xorg.libXi
            libpulseaudio
            alsa-lib
            # Flutter web
            chromium
          ];

          ANDROID_HOME = androidSdkRoot;
          ANDROID_SDK_ROOT = androidSdkRoot;
          JAVA_HOME = pkgs.jdk17.home;
          CHROME_EXECUTABLE = "${pkgs.chromium}/bin/chromium";

          # Emulator GPU acceleration
          LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath [
            pkgs.vulkan-loader
            pkgs.libGL
            pkgs.mesa
          ];

          shellHook = ''
            # git-hooks.nix sets a relative hooksPath, which linked worktrees can't resolve. The default path is shared.
            git config --local --unset-all core.hooksPath || true
            ${preCommit.shellHook}
            git config --local --unset-all core.hooksPath || true
            if gitDir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
              prek install --quiet --overwrite --allow-missing-config -c .git-hooks.yaml -t pre-commit -t commit-msg
              # The hooks call prek by store path, so garbage collection must not remove it.
              nix-store --add-root "$gitDir/prek" --realise ${pkgs.prek} >/dev/null
            fi
            export PATH="${androidSdkRoot}/platform-tools:${androidSdkRoot}/emulator:${androidSdkRoot}/cmdline-tools/latest/bin:$PATH"
            export ANDROID_USER_HOME="$HOME/.android-studio-nix"
            export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"

            # Create writable directories for AVDs and Android Studio config
            mkdir -p "$ANDROID_AVD_HOME"
            mkdir -p "$ANDROID_USER_HOME/.android"

            # Copy licenses to writable location if needed
            if [ ! -d "$ANDROID_USER_HOME/licenses" ]; then
              cp -r "${androidSdkRoot}/licenses" "$ANDROID_USER_HOME/" 2>/dev/null || true
            fi

            echo "Android SDK: $ANDROID_SDK_ROOT"
            echo "AVD Home: $ANDROID_AVD_HOME"
            echo ""
            echo "Available system images:"
            ${androidSdk}/bin/avdmanager list target 2>/dev/null | head -20 || true
          '';
        };
      }
    );
}
