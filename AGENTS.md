# Repository workflow

This is a local-development OAuth/OIDC integration for Aspire. It must validate real protocols; never make tokens or client assertions permissive to simplify tests.

- `src/Aspire.IdentityServer.Hosting`: AppHost API and configuration projections. Preserve deferred endpoint references and Aspire secret parameters.
- `src/Aspire.IdentityServer.Server`: independent Duende process, published as the `TheDotSide.Aspire.IdentityServer.Runtime` NuGet dependency. Local development/testing only.
- `src/Aspire.IdentityServer.Client`: optional, engine-independent assertion helpers and token handlers for outgoing HTTP. Generate a fresh `jti` for each request.
- `src/Aspire.IdentityServer.Authentication`: optional ASP.NET Core configuration, JWT bearer and OpenID Connect, read from the projected sections.
- `src/Aspire.IdentityServer.Testing`: optional helpers that obtain real tokens in the tests of an AppHost.
- `src/Shared`: rules and contract number compiled into both Hosting and the Runtime.
- `samples`: two providers with browser and machine clients; profile claims, a custom identity scope, a simulated MFA, a sign-up form, refresh tokens, and token exchange, within a provider and between two, with private-key and secret authentication.
- `tests`: TUnit on Microsoft Testing Platform. `UnitTests` builds in-memory application models without network or a started AppHost; `DistributedTests` shares one real AppHost with isolated browser contexts.

# Skills

Read the matching skill before you start, even when your tool did not load it by itself:

- `.claude/skills/implement-change/SKILL.md`: change code, tests, packaging or behavior in this repository, up to the pull request.
- `.claude/skills/publish-release/SKILL.md`: publish a version. For maintainers, on their explicit request only.
- `skills/aspire-identityserver/SKILL.md`: use the published packages in another solution. Users install it in their own projects, so a change to the public API or to visible behavior updates it in the same pull request.

# Contributing

- One branch and one pull request per change. commitlint checks every commit message and the pull request title, which becomes the squash commit on `main`: use conventional commits.
- Push, open a pull request, merge, tag or publish only when the user asks for that step. An approval covers one step, not the next one.
- `Version` in `Directory.Build.props` is always the next version, with an `Unreleased` entry in `CHANGELOG.md` written for package users.
- Hosting and the Runtime share a versioned contract: any change to the `IdentityServer__*` variables that Hosting writes increments `RuntimeContract.Version` in `src/Shared/RuntimeContract.cs`.
- The guides in `docs/` and the GitHub releases are in French and say « tu ». Everything else is in English: README, changelog, code, commits and pull requests. `pwsh eng/check-docs.ps1` compares the versions that the guides state with the repository files.

# Build and packages

Target .NET 10 and .NET 11. Build with the SDK in `global.json` and install both runtimes to execute the full suite; package consumers targeting .NET 10 can retain SDK 10. The `Aspire.Hosting` version in `Directory.Packages.props` is the floor of the published Hosting package: raise it deliberately; the repository AppHost, testing packages and SDK may follow later patches. Run `dotnet build`, `dotnet test`, `pwsh eng/pack.ps1`, then `pwsh eng/package-smoke.ps1` for changes affecting packaging. The smoke script consumes actual packages for both frameworks with matching SDK families in isolated temporary projects/caches. No Docker dependency.

NuGet archives contain only this repository's assemblies. Duende and other third-party code must remain ordinary NuGet dependencies, with their original licenses. Do not bundle those binaries or claim our MIT license covers them.

Never place keys, client secrets, tokens or test traces in tracked files. `artifacts`, `work`, `bin` and `obj` are ignored. Built runtime folders can contain restored third-party assemblies and must not be published as project-owned software.

Do not claim lower RAM/startup time than Keycloak without a reproducible comparison. An Aspire startup measurement alone is not that comparison. Keep platform/CI validation claims limited to runs actually completed.

# Formatting and analysis

CSharpier is the only C#/XML whitespace formatter. Restore the pinned local tool with `dotnet tool restore`, format with `dotnet csharpier format .`, and verify with `dotnet csharpier check .`. Do not use `dotnet format whitespace` alongside it. `dotnet format analyzers` may apply semantic analyzer code fixes, followed by CSharpier.

Meziantou.Analyzer is a private global package reference in `Directory.Packages.props`. Keep the rule policy and justified exceptions in the root `.editorconfig`; preserve warnings-as-errors. Never add this development analyzer as a dependency of the published packages.

Run `pwsh eng/setup.ps1` once per checkout to restore local tools and enable the versioned `.githooks` directory. The pre-commit hook formats and re-stages only staged C#/XML files without unstaged changes. It rejects partially staged files without modifying their index or working content. Do not bypass this behavior by staging unrelated files.
