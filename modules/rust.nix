{
  rust-overlay,
  pkgs,
  ...
}:

{
  # Adds pkgs.rust-bin. Does not replace pkgs.rustc, so nixpkgs crates stay
  # on the stable compiler. Latest nightly moves when `nfu` updates the
  # rust-overlay pin. rustup is not installed.
  nixpkgs.overlays = [
    rust-overlay.overlays.default
    (final: prev: {
      rust-nightly = final.rust-bin.nightly.latest.default.override {
        extensions = [
          "rust-src"
          "rustfmt"
          "clippy"
          "rust-analyzer"
          "rustc-codegen-cranelift-preview"
        ];
      };
    })
  ];

  environment.systemPackages = [
    pkgs.rust-nightly
    pkgs.mold
    pkgs.kache
    pkgs.cargo-sweep
  ];
}
