# callPackage-style, so `.override { buildGoModule = …; }` swaps the Go.
{ lib, buildGoModule }:
buildGoModule {
  pname = "fiken-go";
  version = "0-unstable-2026-12-01";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./go.mod
      ./go.sum
      # i18n/i18n.go embeds the locale files.
      ./i18n/locales
      (lib.fileset.fileFilter (f: f.hasExt "go") ./.)
    ];
  };
  vendorHash = "sha256-HCo4pyf48S+ri3M7LbKnvp+fhifnJgUkdR260Vrr+Wc=";
  meta = {
    description = "CLI and MCP server for the Fiken API";
    homepage = "https://github.com/kradalby/fiken-go";
    mainProgram = "fiken";
  };
}
