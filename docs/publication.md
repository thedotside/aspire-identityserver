# Publier une version sur NuGet

[Documentation](README.md) · [Développement](developpement.md) · [Installation](demarrage.md)

Un tag SemVer sans préfixe déclenche la publication des cinq packages sous l'organisation NuGet **TheDotSide**. Par exemple, le tag `11.6.0` publie la version stable `11.6.0` ; un suffixe comme `-rc.1` désigne une préversion.

## Versions stables et compatibilité

`10.0.0` est la première version stable : elle reprend `0.1.0-alpha.5`, sans changement de comportement OAuth/OIDC ni rupture d'API publique. Elle cible .NET 10, conserve le contrat Hosting/Runtime 3 et demande Aspire 13.6.5 au minimum. Le saut de numéro rend la famille .NET lisible ; il ne représente pas dix versions fonctionnelles du produit.

La famille majeure suit la version .NET qui motive sa sortie, mais la liste des frameworks pris en charge reste explicite. La version stable `11.0.0` conserve les assets .NET 10 et ajoute les assets .NET 11 ; la [matrice de compatibilité](compatibilite-dotnet.md) décrit les SDK, les tests et la politique du moteur Duende. Le numéro seul ne prouve pas cette compatibilité.

À partir des versions stables, un correctif corrige un défaut sans rupture de l'API publique, une version mineure ajoute des fonctionnalités compatibles et une rupture exige une version majeure accompagnée d'un guide de migration. Les fonctionnalités internes du moteur Duende suivent la politique de leur éditeur. Le périmètre reste le développement et les tests locaux, avec une mémoire réinitialisée au redémarrage.

Le [tableau de migration](compatibilite-dotnet.md#migrer-dune-version-à-lautre) donne le contrat Hosting/Runtime et le plancher Aspire de chaque version.

## Publier depuis main

1. Vérifie que la CI du dernier commit de `main` a réussi et que l'entrée `Unreleased` du [CHANGELOG](../CHANGELOG.md) décrit tout ce qui change pour un consommateur.
2. Ouvre une PR `chore(release): prepare <version>` qui date cette entrée (`## <version> - AAAA-MM-JJ`), puis fais-la fusionner. Le workflow refuse un tag sans entrée datée.
3. Pose un tag annoté sur le commit de fusion de cette PR, et non sur le dernier de `main` : Renovate fusionne ses PR tout seul, et l'une d'elles a pu passer entre-temps.

   ```powershell
   git fetch origin
   $commit = gh pr view <numéro> --json mergeCommit --jq .mergeCommit.oid
   git tag -a <version> $commit -m "Release <version>: <summary>"
   git push origin <version>
   ```

4. Suis le workflow [`publish-nuget`](../.github/workflows/publish.yml) jusqu'à la fin du job `publish`. Si l'attente de l'indexation échoue, les archives sont déjà envoyées : relance le job avec `gh run rerun <id> --failed`, sans nouveau tag ni nouvelle version.
5. Ouvre aussitôt une PR `chore: start <version suivante> development`, et fais-la fusionner avant toute autre :
   - dans les propriétés MSBuild, `Version` passe à la version suivante et `PackageValidationBaselineVersion` à la version publiée ;
   - le CHANGELOG reçoit une entrée `## <version suivante> - Unreleased` ;
   - la doc donne la version suivante aux endroits que `pwsh eng/check-docs.ps1` signale ;
   - `dotnet restore --force-evaluate` met à jour les fichiers `packages.lock.json`.
6. Crée la release GitHub du tag, marquée « Latest ». Elle est en français, avec un titre `<version> — <thème>`, puis les nouveautés, la migration et les liens des cinq packages. La [release 11.4.0](https://github.com/thedotside/aspire-identityserver/releases/tag/11.4.0) sert de modèle.

L'étape 5 passe avant toute autre PR, car la CI des branches refuse une version déjà présente sur nuget.org : les archives d'une branche ne peuvent pas porter une version publiée. Tant que ce changement n'est pas fusionné, toutes les PR échouent, celles de Renovate comprises. Une panne réseau vers nuget.org ne produit qu'un avertissement.

Choisis un nouveau numéro à chaque publication. Les tags acceptent `X.Y.Z` et `X.Y.Z-prerelease`, sans `v`, sans zéros de tête dans les nombres et sans métadonnées `+build`. Les préversions peuvent contenir plusieurs identifiants, comme `0.2.0-rc.1`.

Le tag doit pointer vers un commit appartenant à l'historique de `main`. Le pipeline contrôle cette condition avant le build. La version du tag est injectée dans le build, dans les cinq packages et dans les tests de consommation ; elle remplace la version locale de `Directory.Build.props` pour cette exécution. Il n'est donc pas nécessaire de modifier les versions des scripts avant chaque tag.

## Chaîne de validation et de publication

Le déclencheur GitHub est dans [.github/workflows/publish.yml](../.github/workflows/publish.yml). Les étapes sont sourcées dans [pipelines/build](../pipelines/build/action.yml) et [pipelines/publish](../pipelines/publish/action.yml).

1. Le job `verify` vérifie le tag et son rattachement à `main`, restaure .NET et les dépendances, contrôle CSharpier, compile et exécute les tests de protocoles et navigateur.
2. Il construit les cinq archives et les consomme dans un AppHost temporaire avec un cache NuGet isolé. Les archives vérifiées sont conservées dans l'artefact `packages-and-test-results`.
3. Le job `publish` démarre uniquement si `verify` réussit. Il récupère ces mêmes archives, vérifie leurs identifiants, versions et révision source, puis demande un jeton NuGet temporaire via OIDC.
4. Il publie `Runtime`, `Client`, `Hosting`, `Testing` puis `Authentication`, chacun après ses dépendances et avec son paquet de symboles `.snupkg`. Seules les cinq archives nommées explicitement sont envoyées ; les résultats de tests ne sont pas publiés sur NuGet.
5. Il attend leur indexation pendant au plus quarante-cinq minutes, puis restaure les packages uniquement depuis nuget.org dans des consommateurs indépendants avec SDK 10/.NET 10 et SDK 11/.NET 11. Chaque consommateur démarre le fournisseur et obtient un token réel avec `private_key_jwt`. Le job de publication dispose d'une heure pour couvrir l'indexation et ces vérifications. NuGet annonce en général moins de quinze minutes, mais les versions `11.4.0` et `11.5.0` en ont demandé dix-huit et vingt-huit.

Une publication réussie atteste donc la validation des packages et leur consommation depuis le registre. La validation de publication s'exécute sur Windows ; la CI des PR couvre aussi Linux.

Les publications sont sérialisées et une publication en cours n'est pas annulée par un nouveau tag. En cas d'interruption après un envoi partiel, relance le workflow GitHub existant : `--skip-duplicate` ignore les versions déjà présentes. Une version publiée reste immuable ; une correction nécessite une nouvelle version et un nouveau tag.

## Configuration initiale de Trusted Publishing

Chaque membre utilise son compte NuGet personnel. L'organisation **TheDotSide** possède les packages ; un compte Microsoft partagé n'est pas nécessaire.

Dans NuGet, le compte personnel administrateur crée une politique **Trusted Publishing** avec les paramètres suivants :

| Champ | Valeur |
| --- | --- |
| Package Owner | `TheDotSide` |
| Repository Owner | `thedotside` |
| Repository | `aspire-identityserver` |
| Workflow File | `publish.yml`, sans chemin |
| Environment | `nuget`, l'environnement GitHub du job de publication : un jeton n'est alors délivré qu'à ce job. |
| Package pattern | `TheDotSide.Aspire.IdentityServer.*` |
| Scopes | Publier de nouveaux packages et de nouvelles versions, sans droit d'unlisting. |

Dans les variables Actions du dépôt GitHub, `NUGET_USER` contient le nom du **compte personnel qui a créé la politique**, ici `Jean_Guy`. Il ne contient ni l'adresse e-mail ni le nom de l'organisation. Ce nom de profil n'est pas un secret.

Le job de publication possède `contents: read`, `actions: read` pour récupérer les archives, et `id-token: write`. L'action `NuGet/login`, épinglée par SHA, échange le jeton GitHub contre une clé NuGet temporaire immédiatement avant l'envoi. Aucune clé NuGet permanente n'est stockée dans le dépôt ou dans les secrets Actions.

La politique reste liée au compte qui l'a créée et à son appartenance à l'organisation.

Références officielles : [Trusted Publishing](https://learn.microsoft.com/en-us/nuget/nuget-org/trusted-publishing), [action NuGet/login](https://github.com/NuGet/login), [organisations NuGet](https://learn.microsoft.com/en-us/nuget/nuget-org/organizations-on-nuget-org).

## Protéger la publication

Sans protection, quiconque a le droit d'écriture sur le dépôt peut publier sous **TheDotSide** en poussant un tag. Le workflow exécute le job `publish` dans l'environnement GitHub `nuget`, et toutes les actions sont épinglées par SHA, avec leur version en commentaire, tenues à jour par Renovate (`helpers:pinGitHubActionDigests`). Le reste se règle dans les paramètres, par un administrateur :

1. **Règles sur `main`** (ruleset) : historique linéaire, fusion en squash ou rebase, PR approuvée, discussions résolues, et `verify (ubuntu-latest)`, `verify (windows-latest)` et `commits` réussis sur une branche à jour.
2. **Règles sur les tags** (ruleset) : créer, déplacer ou supprimer un tag est réservé aux mainteneurs.
3. **Environnement `nuget`** (Settings → Environments) : seuls les tags `[0-9]*.[0-9]*.[0-9]*` y déploient. Y ajouter des relecteurs requis imposerait une approbation entre `verify` et `publish`.
4. **Politique NuGet** : garde `nuget` dans le champ Environment de la politique Trusted Publishing, ci-dessus.
5. **Jeton Renovate** : `RENOVATE_TOKEN` peut écrire sur le contenu et les workflows, et Renovate fusionne ses PR avec lui. L'application Mend Renovate, ou un jeton limité aux branches de PR, laisserait cette fusion à une personne. Ce choix est à rediscuter.

## Vérifier une version publiée

Les cinq packages sont sur nuget.org : [Hosting](https://www.nuget.org/packages/TheDotSide.Aspire.IdentityServer.Hosting), [Runtime](https://www.nuget.org/packages/TheDotSide.Aspire.IdentityServer.Runtime), [Client](https://www.nuget.org/packages/TheDotSide.Aspire.IdentityServer.Client), [Authentication](https://www.nuget.org/packages/TheDotSide.Aspire.IdentityServer.Authentication) et [Testing](https://www.nuget.org/packages/TheDotSide.Aspire.IdentityServer.Testing).

Pour relancer la vérification sans source locale, utilise `eng/package-smoke.ps1` depuis une copie de travail du tag, afin de retrouver son plancher Aspire :

```powershell
git switch --detach <version>
pwsh eng/package-smoke.ps1 -Version <version> -FromNuGet
```

## Réserver le préfixe TheDotSide.

La création de l'organisation et OIDC n'attribuent pas automatiquement le badge de préfixe réservé. La réservation de `TheDotSide.` fait l'objet d'une demande séparée à `account@nuget.org`, avec le propriétaire NuGet `TheDotSide` et les éléments identifiant l'équipe.

Après acceptation par NuGet, seuls les propriétaires autorisés peuvent créer de nouveaux packages correspondant au préfixe protégé. Le badge indique l'origine du package ; il ne certifie pas sa sécurité ni la qualité de son code. Les packages existants détenus par d'autres propriétaires ne sont pas transférés par cette réservation.

Voir [la procédure officielle et ses critères](https://learn.microsoft.com/en-us/nuget/nuget-org/id-prefix-reservation). La documentation et la présence du nom `TheDotSide.` ne constituent pas une preuve d'acceptation de la réservation.
