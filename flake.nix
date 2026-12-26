{
  description = "fiken-go — Go library, CLI, and MCP server for the Fiken API";

  # Placeholders so plain flakes can `follows` them (manic-systems/tack#260);
  # the real inputs are tack pins (.tack/pins.toml).
  inputs = {
    empty = {
      url = "file+https://raw.githubusercontent.com/NixOS/nixpkgs/619c39f6eac5d1ed6b8f073a9414baf7034b2356/nixos/tests/empty-file";
      flake = false;
    };
    nixpkgs.follows = "empty";
    go.follows = "empty";
    flake-utils.follows = "empty";
  };

  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) {
        overrides = args.tackOverrides or { };
        flakeInputs = args;
      };
      inherit (inputs) nixpkgs flake-utils;
      kn = inputs.kranix.lib;
      callApp = pkgs: kn.callGoApp pkgs inputs.go ./package.nix { };
      module = import ./nix/module.nix { inherit callApp; };
    in
    {
      overlays.default = final: _: { fiken = callApp final; };

      nixosModules = {
        fiken-mcp = module;
        default = module;
      };
    }
    # eachDefaultSystem still lists x86_64-darwin, which nixpkgs 26.11 dropped:
    # evaluating any output for it throws.
    // flake-utils.lib.eachSystem [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        fiken = callApp pkgs;
        common = {
          inherit pkgs;
          root = ./.;
          pname = "fiken-go";
          inherit (fiken) vendorHash;
          goSource = inputs.go;
          package = fiken;
          embedDirs = [ (./. + "/i18n/locales") ];
          prettier = true;
          # The spec is upstream's file.
          treefmtExtra.settings.global.excludes = [ "api/**" ];
        };
        tools = kn.goDevTools common;
      in
      {
        packages.default = fiken;

        formatter = kn.formatter common;

        checks = {
          # Runs the unit tests too (package.nix keeps doCheck on).
          build = fiken;
          golangci-lint = kn.goLint common;
          formatting = kn.goFormat common;

          # `go generate ./...` drift. ogen, cmd/fiken-mutating-gen and
          # cmd/fiken-i18n-scaffold read api/fiken-openapi.yaml, which is not a
          # Go file, so the filtered source has to opt it in. ogen comes from
          # go.mod's `tool` directive, so it regenerates with the pinned version.
          # gofumpt and goimports are the last //go:generate lines in
          # fiken/doc.go. The local `codegen-clean` hook does nothing for a
          # commit pushed from a machine without it installed.
          generate = kn.goGenerate (
            common
            // {
              extraSrc = [ (./. + "/api/fiken-openapi.yaml") ];
              preGen = "go run ./cmd/fiken-spec-lint -ignore startTime,endTime";
              nativeCheckInputs = [
                tools.gofumpt
                tools.gotools
              ];
            }
          );
        }
        # NixOS VM test for the fiken-mcp module. Plain-HTTP only;
        # tsnet can't reach the control plane inside the sandbox.
        // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          fiken-mcp-module = pkgs.testers.nixosTest (
            import ./nix/tests/fiken-mcp.nix {
              inherit pkgs module;
              inherit (pkgs) lib;
            }
          );
        };

        devShells.default = pkgs.mkShell {
          packages = [
            tools.go
            tools.gopls
            tools.gofumpt
            tools.gotools # provides goimports
            tools.golangci-lint
            pkgs.gotestsum
            pkgs.gotests
            pkgs.difftastic
            pkgs.prek
            pkgs.ogen
            pkgs.prettier
            pkgs.nixfmt
            pkgs.git
          ];

          shellHook = ''
            # Never fetch a toolchain: a go.mod ahead of the pinned Go must be a
            # loud error, not a silent download from go.dev outside the store.
            export GOTOOLCHAIN=local
            echo "fiken-go devShell — Go $(go version | cut -d' ' -f3)"
          '';
        };
      }
    );
}
