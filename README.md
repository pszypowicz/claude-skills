# claude-skills

A small Claude Code marketplace of plugins I use day to day. Nothing here is proprietary; publishing it so you can install the same skills I do.

## Install

```
/plugin marketplace add pszypowicz/claude-skills
/plugin install <plugin-name>@claude-skills
```

Once added, `/plugin` lists everything the marketplace offers. The marketplace is named `claude-skills`, after the `name` in `.claude-plugin/marketplace.json`.

## Plugins

| Plugin                                                                                            | Version | What it does                                                                                                                                                                                                                                                                                                                                                             |
| ------------------------------------------------------------------------------------------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [`ado`](plugins/ado/skills/ado/SKILL.md)                                                          | 3.3.1   | Azure DevOps operations: PRs, pipelines, policies, builds, variable groups, environments, feeds, branches, work items, comments. Uses `az` CLI with PAT auth from the environment, falling back to `az login` tokens.                                                                                                                                                    |
| [`swift-concurrency`](plugins/swift-concurrency/skills/swift-concurrency/SKILL.md)                | 1.0.0   | Diagnose data races, implement actor isolation, resolve Sendable issues, fix `@Observable` + `@MainActor` interaction problems, and guide Swift 6 migration.                                                                                                                                                                                                             |
| [`modern-swift`](plugins/modern-swift/skills/modern-swift/SKILL.md)                               | 1.0.0   | Swift language features beyond concurrency: attributes (`@available`, `@discardableResult`, `@frozen`, `@inlinable`, `@backDeployed`, `@resultBuilder`, `@propertyWrapper`) and macro usage (`#Preview`, custom macros).                                                                                                                                                 |
| [`go-dev`](plugins/go-dev/skills/go-dev/SKILL.md)                                                 | 1.0.0   | Go development with a toolchain-first verification workflow: writing, testing, debugging, profiling, and dependency management.                                                                                                                                                                                                                                          |
| [`house-style`](plugins/house-style/skills/house-style/SKILL.md)                                  | 1.1.0   | Flag house-style violations in written prose and in git and gh message text: em dashes, non-ASCII bytes in PowerShell files, buzzwords, and filler phrases. Ships a word list and merges an optional user list.                                                                                                                                                          |
| [`github`](plugins/github/README.md)                                                              | 1.0.0   | GitHub's remote MCP server, limited to documentation search and the read-only security toolsets: code scanning, secret scanning, Dependabot alerts, and security advisories. Authenticates with the `gh` CLI keyring token, so no token variable is needed.                                                                                                              |
| [`timestamps`](plugins/timestamps/README.md)                                                      | 0.2.0   | Show when each prompt, reply block, and tool call in the transcript was produced, as a dim time at the right edge of the row.                                                                                                                                                                                                                                            |
| [`ha-integration-upgrade`](plugins/ha-integration-upgrade/skills/ha-integration-upgrade/SKILL.md) | 0.2.0   | Move a Home Assistant custom integration to the next core release, one minor at a time. Reports what breaks, what is deprecated, which new core helpers simplify the code, and which new capabilities open up, each with evidence from the developer blog or the core source at the release tags.                                                                        |
| [`unifi`](plugins/unifi/skills/unifi/SKILL.md)                                                    | 1.0.0   | Read-only investigation of a local UniFi console. Devices, clients, sites, and firmware come from the Integration API, and firewall rules, routes, DHCP leases, logs, Protect streams, and packet capture come over SSH. Reads credentials from environment variables, and can pin a self-signed console certificate.                                                    |
| [`ampio`](plugins/ampio/skills/ampio/SKILL.md)                                                    | 0.1.0   | Probe an Ampio M-SERV broker safely, explain what an `/api` verb does on the wire, and review the logic programmed in Ampio Designer (module conditions, integrations, scenes) to find conflicts and dead rules and propose fixes. Runs the `ampio-mqtt` command line through `uvx`.                                                                                     |
| [`fork-rebase`](plugins/fork-rebase/skills/fork-rebase/SKILL.md)                                  | 0.1.0   | Move a fork's personal patch stack onto a new upstream release. A Claude subagent and Codex review every patch independently: did upstream make it redundant, is it still correct on the new base, what does it cost on hot paths, and is it still wanted. History is rewritten only after you approve the verdicts. Per-fork facts come from a private companion skill. |

## Layout

```
.claude-plugin/marketplace.json    # marketplace manifest
plugins/<name>/
  .claude-plugin/plugin.json       # per-plugin manifest
  .mcp.json                        # MCP server definitions, where applicable
  skills/<skill>/SKILL.md          # skill entry point
  skills/<skill>/references/       # supporting reference material
  skills/<skill>/scripts/          # bundled shell scripts, where applicable
  bin/                             # executables on the Bash tool's PATH while the plugin is enabled, where applicable
  libexec/                         # helpers those executables call, kept off PATH, where applicable
  commands/                        # slash commands, where applicable
  hooks/                           # hook scripts and hooks.json, where applicable
  rules/                           # data files the hooks read, where applicable
  types/                           # TypeScript declarations of a hooks module's state, where applicable
  tests/                           # test suites for bundled scripts, where applicable
```

## License

MIT - see [LICENSE](LICENSE).
