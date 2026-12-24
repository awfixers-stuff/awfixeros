#!/usr/bin/env bun
/**
 * Bun-only command guard.
 *
 * Wrapped by ~/.local/bin/{node,nodejs,npm,npx,pnpm,pnpx,yarn,yarnpkg,corepack}
 * (and the matching home-manager package). Instead of running the blocked
 * Node toolchain, it prints one JSON object to stderr describing the Bun
 * replacement and exits 127.
 *
 * Bun-installed global CLIs (wrangler, stripe, clerk, ...) ship with a
 * `#!/usr/bin/env node` shebang; when the guard is reached that way it
 * transparently re-execs the script with Bun so those tools keep working.
 *
 * Usage: bun guard.ts <blocked-command> [args...]
 */
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { basename, resolve, sep } from "node:path";

const BUN = process.execPath;
const tool = process.argv[2];
const args = process.argv.slice(3);

type Replacement = { use: "bun" | "bunx"; argv: string[] };

const bun = (rest: string[] = []): Replacement => ({ use: "bun", argv: ["bun", ...rest] });
const bunx = (rest: string[] = []): Replacement => ({ use: "bunx", argv: ["bunx", ...rest] });

const VERSION_FLAGS = new Set(["-v", "-V", "--version"]);

function hasVersionFlag(argv: string[]): boolean {
  return argv.some((arg) => VERSION_FLAGS.has(arg));
}

/** Splits leading flags (`--silent`, etc.) from the subcommand and its args. */
function splitCommand(argv: string[]): { flags: string[]; sub?: string; rest: string[] } {
  let index = 0;
  while (index < argv.length && argv[index].startsWith("-")) index += 1;
  return {
    flags: argv.slice(0, index),
    sub: index < argv.length ? argv[index] : undefined,
    rest: argv.slice(index + 1),
  };
}

function hasPackageArg(argv: string[]): boolean {
  return argv.some((arg) => !arg.startsWith("-"));
}

/** Translate npm/pnpm/yarn-only install flags Bun spells differently. */
function normalizeAddArgs(argv: string[]): string[] {
  const out: string[] = [];
  for (const arg of argv) {
    if (arg === "--save" || arg === "-S" || arg === "--save-prod") continue;
    if (arg === "--save-dev" || arg === "-D") out.push("-d");
    else out.push(arg);
  }
  return out;
}

function normalizeBunxArgs(argv: string[]): string[] {
  const out: string[] = [];
  for (const arg of argv) {
    if (arg === "-y" || arg === "--yes" || arg === "-q" || arg === "--quiet") continue;
    out.push(arg);
  }
  if (out[0] === "--") out.shift();
  return out;
}

function mapInstall(rest: string[]): Replacement {
  if (rest.length === 0) return bun(["install"]);
  if (!hasPackageArg(rest)) return bun(["install", ...rest]);
  return bun(["add", ...normalizeAddArgs(rest)]);
}

function mapScriptCommand(sub: string, rest: string[]): Replacement | null {
  switch (sub) {
    case "run":
    case "run-script":
      return bun(["run", ...rest]);
    case "test":
    case "t":
    case "tst":
      return bun(["test", ...rest]);
    case "start":
    case "stop":
    case "restart":
      return bun(["run", sub, ...rest]);
    case "create":
      return bun(["create", ...rest]);
    case "init":
      return bun(["init", ...rest]);
    case "publish":
      return bun(["publish", ...rest]);
    case "update":
    case "up":
    case "upgrade":
      return bun(["update", ...rest]);
    case "outdated":
      return bun(["outdated", ...rest]);
    case "audit":
      return bun(["audit", ...rest]);
    case "link":
      return bun(["link", ...rest]);
    case "unlink":
      return bun(["unlink", ...rest]);
    default:
      return null;
  }
}

function mapRemove(rest: string[]): Replacement {
  return bun(["remove", ...rest]);
}

function mapNpm(argv: string[]): Replacement {
  const { sub, rest } = splitCommand(argv);
  if (!sub) return hasVersionFlag(argv) ? bun(["--version"]) : bun();
  switch (sub) {
    case "i":
    case "install":
    case "in":
    case "ins":
    case "inst":
    case "insta":
    case "instal":
    case "isnt":
    case "isnta":
    case "isntal":
    case "isntall":
    case "add":
      return mapInstall(rest);
    case "uninstall":
    case "remove":
    case "rm":
    case "r":
    case "un":
      return mapRemove(rest);
    case "ci":
      return bun(["install", "--frozen-lockfile", ...rest]);
    case "exec":
    case "x":
      return bunx(normalizeBunxArgs(rest));
    case "version":
      return bun(["--version"]);
    case "ls":
    case "list":
    case "ll":
    case "la":
      return bun(["pm", "ls", ...rest]);
    case "why":
      return bun(["pm", "why", ...rest]);
    case "cache":
      return bun(["pm", "cache", ...rest]);
    case "view":
    case "info":
      return bun(["info", ...rest]);
    case "pack":
      return bun(["pm", "pack", ...rest]);
    default:
      return mapScriptCommand(sub, rest) ?? bun([sub, ...rest]);
  }
}

function mapPnpm(argv: string[]): Replacement {
  const { sub, rest } = splitCommand(argv);
  if (!sub) return hasVersionFlag(argv) ? bun(["--version"]) : bun(["install"]);
  switch (sub) {
    case "dlx":
    case "exec":
      return bunx(normalizeBunxArgs(rest));
    case "i":
    case "install":
    case "add":
      return mapInstall(rest);
    case "uninstall":
    case "remove":
    case "rm":
    case "un":
      return mapRemove(rest);
    case "run":
      return bun(["run", ...rest]);
    case "test":
    case "t":
      return bun(["test", ...rest]);
    case "start":
    case "stop":
    case "restart":
      return bun(["run", sub, ...rest]);
    case "why":
      return bun(["pm", "why", ...rest]);
    default:
      return mapScriptCommand(sub, rest) ?? bun([sub, ...rest]);
  }
}

function mapYarn(argv: string[]): Replacement {
  const { sub, rest } = splitCommand(argv);
  if (!sub) return hasVersionFlag(argv) ? bun(["--version"]) : bun(["install"]);
  switch (sub) {
    case "dlx":
    case "exec":
      return bunx(normalizeBunxArgs(rest));
    case "add":
      if (rest.length === 0) return bun(["install"]);
      return bun(["add", ...normalizeAddArgs(rest)]);
    case "install":
      return bun(["install", ...rest]);
    case "remove":
      return mapRemove(rest);
    case "global": {
      const action = rest[0];
      if (action === "add") return bun(["add", "-g", ...normalizeAddArgs(rest.slice(1))]);
      if (action === "remove") return bun(["remove", "-g", ...rest.slice(1)]);
      return bun(rest.slice(1));
    }
    case "cache":
      return bun(["pm", "cache", ...rest]);
    case "why":
      return bun(["pm", "why", ...rest]);
    case "upgrade":
      return bun(["update", ...rest]);
    default:
      return mapScriptCommand(sub, rest) ?? bun([sub, ...rest]);
  }
}

function mapNpx(argv: string[]): Replacement {
  const rest = normalizeBunxArgs(argv);
  return bunx(rest);
}

function mapNode(argv: string[]): Replacement {
  if (argv.length > 0 && argv.every((arg) => VERSION_FLAGS.has(arg))) return bun(["--version"]);
  const mapped: string[] = [];
  for (const arg of argv) {
    if (arg === "--test") mapped.push("test");
    else if (arg === "--run") mapped.push("run");
    else mapped.push(arg);
  }
  return bun(mapped);
}

function map(toolName: string, argv: string[]): Replacement {
  switch (toolName) {
    case "node":
    case "nodejs":
      return mapNode(argv);
    case "npm":
      return mapNpm(argv);
    case "npx":
      return mapNpx(argv);
    case "pnpm":
      return mapPnpm(argv);
    case "pnpx":
      return bunx(normalizeBunxArgs(argv));
    case "yarn":
    case "yarnpkg":
      return mapYarn(argv);
    case "corepack":
      return bun();
    default:
      return bun();
  }
}

/**
 * True when node was reached through a `#!/usr/bin/env node` script that Bun
 * itself installed globally (~/.bun/bin/wrangler, ~/.bun/bin/cf, ...).
 */
function isBunGlobalNodeScript(argv: string[]): boolean {
  const candidate = argv.find((arg) => !arg.startsWith("-"));
  if (!candidate) return false;
  const globalRoot = resolve(process.env.BUN_INSTALL || `${process.env.HOME}/.bun`, "install", "global");
  let path = resolve(process.cwd(), candidate);
  try {
    if (!existsSync(path)) return false;
    path = realpathSync(path);
    if (path !== globalRoot && !path.startsWith(`${globalRoot}${sep}`)) return false;
    const firstLine = readFileSync(path, "utf8").slice(0, 256).split("\n", 1)[0];
    return firstLine.startsWith("#!") && /(^|\s|\/)node(\s|$)/.test(firstLine);
  } catch {
    return false;
  }
}

function quote(arg: string): string {
  if (/^[A-Za-z0-9_@%+=:,./-]+$/.test(arg)) return arg;
  return `'${arg.replace(/'/g, `'\\''`)}'`;
}

function commandOf(argv: string[]): string {
  return argv.map(quote).join(" ");
}

if (!tool) {
  process.stderr.write(
    `${JSON.stringify({
      error: "guard_misuse",
      code: "BUN_ONLY",
      message: "bun-guard must be invoked via a blocked command name (node, npm, npx, pnpm, pnpx, yarn, corepack).",
    })}\n`,
  );
  process.exit(2);
}

if ((tool === "node" || tool === "nodejs") && isBunGlobalNodeScript(args)) {
  const child = Bun.spawn([BUN, ...args], { stdin: "inherit", stdout: "inherit", stderr: "inherit" });
  process.exit(await child.exited);
}

const replacement = map(basename(tool), args);
const command = commandOf(replacement.argv);
const payload = {
  error: "blocked_node_tooling",
  code: "BUN_ONLY",
  blocked: tool,
  args,
  use: replacement.use,
  command,
  message: `\`${tool}\` is blocked in this environment. Use ${replacement.use} instead: ${command}`,
  reason:
    "This environment is Bun-only. node, npm, npx, pnpm, pnpx, yarn, and corepack are disabled; run JavaScript and TypeScript with bun, and run packages with bunx.",
  exit_code: 127,
};

process.stderr.write(`${JSON.stringify(payload)}\n`);
process.exit(127);
