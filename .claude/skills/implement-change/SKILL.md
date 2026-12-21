---
name: implement-change
description: Use when adding a feature, fixing a bug, or changing behavior, tests or packaging in the thedotside/aspire-identityserver repository, and before committing or opening a pull request there.
metadata:
  internal: "true"
---

# Implement a change

A change is complete when the code, the tests, the contract, the French guides, the consumer skill and the changelog say the same thing. The build and `eng/check-docs.ps1` catch some omissions. The table in step 3 covers the others.

## 1. Start from the closest existing change

Most features follow one path: an AppHost method stores a value, Hosting writes it to an `IdentityServer__*` variable, the provider reads it. Each commit of this list went all the way; read the diff of the closest one and reuse its shape:

```bash
git log --oneline -- src/Shared/RuntimeContract.cs
```

| Project under `src` | What belongs there |
| --- | --- |
| `Aspire.IdentityServer.Hosting` | What an AppHost declares. A method refuses an invalid value at once; combinations are checked when the AppHost starts. |
| `Shared` | Rules that Hosting and the provider both apply. |
| `Aspire.IdentityServer.Server` | `ServerConfiguration.cs` models the variables, `Program.cs` configures Duende with them. |
| `Aspire.IdentityServer.Client`, `.Authentication`, `.Testing` | What a consumer calls. No Duende type in their code; `Client` and `Authentication` do not depend on a Duende package either. |

## 2. Write the failing tests first

| Test project | For |
| --- | --- |
| `UnitTests` | Registration rules, the variables that Hosting writes, projections, client helpers. No network, no started AppHost. |
| `DistributedTests` | What the protocol shows: tokens, refusals, browser journeys. All classes share the sample AppHost; a client that only a test needs goes in `AppFixture`, not in the sample. |

Assert on the token, the response or the variable. A test that needs a weaker validation, a permissive certificate check or a longer clock skew is testing the wrong thing.

## 3. Update what goes with it

Go through every row. When its condition holds, the right-hand column is part of the same pull request.

| If the change… | Then also |
| --- | --- |
| adds, renames, removes or reinterprets an `IdentityServer__*` variable | `RuntimeContract.Version` + 1, and the pages that `pwsh eng/check-docs.ps1` then names; the number in `RegistrationRuleTests` and `RuntimeGuardTests`, with any new variable in the list of the first; the variable in the table of `docs/fournisseurs.md`; a row in the migration table of `docs/compatibilite-dotnet.md`; in the changelog, under `### Breaking changes`: “Hosting and Runtime share configuration contract N (what changed): use the same package versions.”; a `BREAKING CHANGE:` footer in the commit |
| adds a public member or option | XML documentation, or the build fails; its row in `docs/reference.md`, starting with « Depuis `X.Y.Z` : »; the guide of its topic; a minor version, see below |
| changes what a user declares, calls, sees or gets | an entry under `Unreleased` in `CHANGELOG.md`; the guide of its topic; `skills/aspire-identityserver`, reference pages included |
| is worth showing | `samples`, where the distributed tests can reach it |
| covers something new with a test | the coverage table of `docs/developpement.md` |
| adds or moves a dependency | `Directory.Packages.props`, `packages.lock.json` through `dotnet restore`, `THIRD-PARTY-NOTICES.md` |

**Minor version.** New API makes the next version a minor one. If `Version` in `Directory.Build.props` is a patch (`11.6.1`), raise it in this pull request (`11.7.0`), together with the `Unreleased` heading of the changelog and each « Depuis » you write. Then `pwsh eng/check-docs.ps1` names the pages to update, and `dotnet restore --force-evaluate` updates the lock files.

## 4. Run the checks of the CI

```bash
dotnet csharpier format .
dotnet build
dotnet test --no-build
pwsh eng/check-docs.ps1
pwsh eng/pack.ps1
pwsh eng/package-smoke.ps1
npm ci --ignore-scripts
npx commitlint --from origin/main --to HEAD
```

- Prerequisites of the full suite: the .NET 10 and .NET 11 runtimes, a trusted development certificate, Chromium installed by the generated Playwright script. `docs/developpement.md` has the commands.
- While you work, run one class: `dotnet test --project tests/Aspire.IdentityServer.UnitTests --treenode-filter "/*/*/ProjectionTests/*"`.
- `pack.ps1` and `package-smoke.ps1` matter when the public API, a dependency, `src/Shared`, the `.targets` file or a script of `eng` changes.
- Report a check that you could not run as not run. Name the operating system you used: the CI covers Windows and Linux.

## 5. Deliver

1. Commit on a branch named after the change (`feature/id-token-lifetime`, `fix/username-case`), in conventional commits.
2. Show the user the branch, the title and the description. Push and open the pull request when they ask for it.
3. Description, in English: `## Summary`, `## Version and contract` when either changes, `## Tests` with the checks that ran and their results.
4. Stop there. A maintainer reviews and merges; merging, tagging and publishing are other requests.
