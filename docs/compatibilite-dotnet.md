# Compatibilité .NET 10 et .NET 11

[Documentation](README.md) · [Installation](demarrage.md) · [Publication](publication.md)

La première version stable `10.0.0` reprend les fonctionnalités de `0.1.0-alpha.5` pour .NET 10. La version stable `11.0.0` conserve .NET 10 et ajoute un ciblage explicite .NET 11. Le numéro majeur sert de repère de famille ; la compatibilité dépend des cibles et des validations ci-dessous.

## Packages et SDK

| Élément | .NET 10 | .NET 11 |
| --- | --- | --- |
| Packages IdentityServer | Asset `net10.0` | Asset `net11.0` |
| SDK du consommateur | SDK 10 | SDK 11 |
| Framework du fournisseur lancé | .NET / ASP.NET Core 10 | .NET / ASP.NET Core 11 |
| Packages d'authentification ASP.NET Core | Famille 10.0 | Famille 11.0 |
| Aspire minimum | 17.0.0 | 17.0.0 |
| Contrat Hosting/Runtime | 7 | 7 |

Un seul identifiant et une seule version de package couvrent les deux frameworks : NuGet choisit l'asset correspondant. Garde Hosting, Runtime et les packages facultatifs à la même version. Le fournisseur reste un processus indépendant ; son fichier `runtimeconfig.json` correspond au framework du consommateur, même si les deux runtimes sont installés. Le mécanisme de roll-forward majeur reste disponible pour les frameworks ultérieurs ; il ne constitue pas une validation de ces versions futures.

Construire ce dépôt nécessite le SDK de [global.json](../global.json). Exécuter les deux cibles de tests demande aussi le runtime ASP.NET Core 10. Les vérifications de packages demandent les SDK 10 et 11 : leurs consommateurs temporaires possèdent chacun leur propre `global.json`, avec un cache NuGet isolé.

```powershell
dotnet build
dotnet test
pwsh eng/pack.ps1
pwsh eng/package-smoke.ps1
```

Pour un seul framework :

```powershell
dotnet test --framework net11.0
dotnet run --project samples/Sample.AppHost --framework net11.0
pwsh eng/package-smoke.ps1 -TargetFramework net11.0
```

Remplace `net11.0` par `net10.0` pour l'autre cible. À chaque PR, la CI exécute les deux suites et vérifie les packages dans les deux familles de SDK, sous Windows et Linux ; macOS n'en fait pas partie. Le résultat d'une révision se lit dans son exécution GitHub Actions.

## Paquets plus récents que le framework partagé

Un graphe `net10.0` peut restaurer une assembly plus récente que celle de .NET 10 : `System.Diagnostics.DiagnosticSource` 11 avec OpenTelemetry `1.21.0` ou plus récent, ou un paquet `Microsoft.Extensions.*` 11. Depuis `11.7.0`, le fournisseur charge la copie la plus récente, comme toute application .NET.

Pour une assembly que le framework partagé fournit aussi, les versions précédentes chargeaient toujours la copie du framework. Le fournisseur s'arrêtait alors au démarrage avec une `FileNotFoundException`, et les ressources qui l'attendaient restaient en `Waiting`. Mets `Hosting` à jour et retire toute cible MSBuild ajoutée pour contourner ce problème.

## Moteur Duende

Le moteur est Duende IdentityServer 8, avec ses dépendances et sa licence d'origine ; [Directory.Packages.props](../Directory.Packages.props) en donne la version exacte. La [politique de support publiée par Duende](https://docs.duendesoftware.com/general/support-and-issues/#supported-versions) annonce seulement .NET 10 pour IdentityServer 8.0 et 8.1 (page consultée le 21 décembre 2026). Les tests de cette intégration sous .NET 11 ne doivent pas être présentés comme une annonce de support ou une certification de Duende sous .NET 11.

Cette distinction vaut aussi pour le statut stable : il concerne notre API et le périmètre de développement et de tests locaux. L'état reste en mémoire, l'écoute limitée au loopback et l'AppHost doit être en `Development` ou `Testing` ; la publication Aspire et la production restent refusées.

## Audit des changements .NET 11

L'audit utilise les [ruptures .NET 11](https://learn.microsoft.com/dotnet/core/compatibility/11) et [ASP.NET Core 11](https://learn.microsoft.com/aspnet/core/breaking-changes/11/overview), en complément des compilations et échanges réels.

| Changement | Conséquence pour cette intégration |
| --- | --- |
| SDK, compilateur et TFM | SDK 11 pour construire les assets `net11.0`, sans retirer `net10.0`. Les avertissements restent des erreurs. |
| Sélection du runtime | Fichier de démarrage distinct pour .NET 11 : une assembly `net11.0` ne doit pas être lancée avec un fichier demandant .NET 10. Le smoke test vérifie aussi l'asset Runtime choisi par NuGet. |
| Projets multicibles lancés par Aspire | Le sample fixe `TargetFramework` avec `WithBuildEnvironment` pour construire et lancer l'API et le web sur la même cible que l'AppHost. |
| OIDC `max_age` / `auth_time` | Les exemples demandent une authentification de moins de cinq minutes. Les parcours navigateur privés, secrets et publics passent par le handler du framework ; aucun switch ne désactive la validation .NET 11 du `auth_time` signé. |
| Microsoft.Extensions dans le framework partagé | Les dépendances directes Http et Options.ConfigurationExtensions sont alignées par TFM. Aucune référence directe aux neuf nouvelles bibliothèques partagées n'est ajoutée. |
| Configuration chaînée et valeurs vides | Les applications qui superposent des sources avec `AddConfiguration` doivent traiter une valeur vide comme une surcharge sous .NET 11. Nos projections conservent leurs noms ; n'utilise pas une chaîne vide comme substitut d'une configuration absente. |
| OpenTelemetry et Kestrel | Conservation des bibliothèques d'instrumentation et des validations HTTP/TLS ; aucun switch ne rétablit des comportements HTTP permissifs. |
| Suppression de DSA sur macOS | Les assertions utilisent RSA/RS256 ; aucun appel DSA dans le dépôt. |
| Compression, TAR et autres ruptures de bibliothèques | Aucun usage des API concernées dans les parcours de tokens ; les archives NuGet restent vérifiées par les scripts de packaging. |
| Matériel x86/x64 | .NET 11 demande x86-64-v2. Les minimums Arm64 restent inchangés ; il ne faut pas confondre minimum matériel et cible ReadyToRun. |

La [validation OIDC `max_age`](https://learn.microsoft.com/aspnet/core/breaking-changes/11/openid-connect-max-age-validates-auth-time), les [valeurs vides chaînées](https://learn.microsoft.com/dotnet/core/compatibility/extensions/11/chained-configuration-empty-string) et les [minimums matériels](https://learn.microsoft.com/dotnet/core/compatibility/jit/11/minimum-hardware-requirements) sont détaillés dans la documentation Microsoft.

Sur un poste où `dotnet --version` affiche 11 mais le build mentionne un ancien SDK, vérifie `MSBuildSDKsPath`. Une valeur héritée peut forcer les targets d'un ancien SDK. Corrige cette surcharge locale ; ne désactive pas le contrôle de framework du SDK.

## Migrer d'une version à l'autre

| Version | Contrat Hosting/Runtime | Aspire minimum |
| --- | --- | --- |
| `10.0.0`, `11.0.0` | 3 | 13.6.5 |
| `11.1.0` | 4 | 13.6.5 |
| `11.2.0` | 4 | 17.0.0 |
| `11.3.0` | 5 | 17.0.0 |
| `11.4.0`, `11.5.0` | 6 | 17.0.0 |
| `11.6.0` et suivantes | 7 | 17.0.0 |

Mets toujours Hosting, Runtime et les packages facultatifs à jour ensemble : un fournisseur d'un autre contrat refuse de démarrer. Mets aussi à jour ensemble les dépendances Aspire de l'AppHost et des tests distribués. Le [changelog](../CHANGELOG.md) liste les changements incompatibles de chaque version, sous « Breaking changes ». Aucune migration de données n'est nécessaire : l'état du fournisseur reste en mémoire.

Tu peux garder `net10.0`, ou choisir `net11.0` avec le SDK correspondant. Voir le [guide d'installation](demarrage.md#installer-dans-une-autre-solution).
