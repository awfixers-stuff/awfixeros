{ pkgs, ... }:

let
  # Keep the CLI, driver, browsers, and MCP server on one nixpkgs revision so
  # browser builds match the Playwright version.
  playwrightTest = pkgs.playwright-test;
  playwrightBrowsers = pkgs.playwright-driver.browsers;
  nodejs = pkgs.nodejs;
in
{
  # `playwright-test` provides the `playwright` CLI and the playwright /
  # @playwright/test packages; `playwright-driver` provides playwright-core and
  # `playwright-mcp` the MCP server. Browsers are NixOS-patched builds.
  environment.systemPackages = [
    playwrightTest
    pkgs.playwright-driver
    playwrightBrowsers
    pkgs.playwright-mcp
  ];

  # PAM/login session environment so vanilla `playwright` / `playwright test` /
  # `playwright-mcp` commands, project-local npm/bun installs, and tools that
  # read Playwright settings use the store browsers instead of downloading
  # FHS builds or writing to ~/.cache/ms-playwright.
  environment.sessionVariables = {
    PLAYWRIGHT_BROWSERS_PATH = "${playwrightBrowsers}";
    PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";
    PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = "1";
    # Nixpkgs' browser builds target Ubuntu 24.04 and Playwright does not
    # recognise NixOS as a host platform on its own.
    PLAYWRIGHT_HOST_PLATFORM_OVERRIDE = "ubuntu-24.04";
    PLAYWRIGHT_NODEJS_PATH = "${nodejs}/bin/node";
    # Used by the local Playwright driver in ~/Projects/build.
    PLAYWRIGHT_NODE = "${nodejs}/bin/node";
    PLAYWRIGHT_NODE_PATH = "${playwrightTest}/lib/node_modules";
    NODE_PATH = [ "${playwrightTest}/lib/node_modules" ];
    PLAYWRIGHT_MCP_BROWSER = "chromium";
    # Headless by default for MCP/agent use; override with
    # PLAYWRIGHT_MCP_HEADLESS=0 when a visible browser is wanted.
    PLAYWRIGHT_MCP_HEADLESS = "1";
  };
}
