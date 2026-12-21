# Développement, tests, packages et dépannage

[Documentation](README.md) · [Démarrage](demarrage.md) · [Référence](reference.md)

## Organisation du dépôt

| Emplacement | Responsabilité |
| --- | --- |
| `src/Aspire.IdentityServer.Hosting` | API AppHost, paramètres secrets et projections. |
| `src/Aspire.IdentityServer.Server` | Runtime Duende local, package `TheDotSide.Aspire.IdentityServer.Runtime`. |
| `src/Aspire.IdentityServer.Client` | Options, assertions et handlers HTTP sortants, indépendants d'Aspire et Duende. |
| `src/Aspire.IdentityServer.Authentication` | Configuration de JWT bearer et d'OpenID Connect depuis les sections projetées. |
| `src/Aspire.IdentityServer.Testing` | Jetons d'utilisateurs et de clients machine pour les tests d'un AppHost. |
| `src/Shared` | Règles et numéro de contrat compilés à la fois dans Hosting et dans le runtime. |
| `samples/Sample.AppHost` | Deux fournisseurs, leurs clients navigateur et machine, claims de profil, scopes d'identité, MFA simulée, inscription et règles de Token Exchange. |
| `samples/Sample.Web` | Connexion et déconnexion OIDC avec chaque client, SPA et appels à l'API par Token Exchange. |
| `samples/Sample.Api` | Validation de tokens de deux IDP et deux composants OAuth sortants. |
| `samples/Sample.ServiceDefaults` | Socle technique des exemples : découverte de services, résilience HTTP, health checks et OpenTelemetry. |
| `tests/Aspire.IdentityServer.UnitTests` | Tests unitaires : projections, règles de l'API, clés et helpers client, sans réseau ni AppHost démarré. |
| `tests/Aspire.IdentityServer.DistributedTests` | Tests distribués : protocoles, Token Exchange et navigateur contre un vrai AppHost d'exemple. |
| `eng` | Construction des packages et vérification d'un consommateur indépendant. |
| `pipelines/build` | Étapes YAML de la CI, sous forme d'action composite GitHub Actions. |
| `pipelines/renovate` | Exécution de Renovate pour proposer les mises à jour de dépendances. |
| `pipelines/publish` | Publication des archives vérifiées avec NuGet OIDC et consommation depuis le registre. |
| `skills` | Skill que les utilisateurs des packages installent pour leur assistant IA. |
| `AGENTS.md`, `.claude/skills` | Instructions et procédures pour les assistants IA qui contribuent au dépôt. |
| `docs` | Guides, exemples de configuration, [décisions](decisions/0001-dossier-runtime-du-fournisseur.md) et suivi des évolutions. |

Les versions sont centralisées dans [Directory.Packages.props](../Directory.Packages.props). La version d'`Aspire.Hosting` y est le **plancher** du package Hosting publié : les consommateurs ont besoin de cette version d'Aspire au minimum, et le smoke test construit ses consommateurs avec elle. Renovate ne la relève qu'après approbation dans le Dependency Dashboard ; l'AppHost du dépôt, les packages de test et le SDK Aspire suivent les correctifs. Les paramètres communs et la version du package figurent dans [Directory.Build.props](../Directory.Build.props).

### Contribuer avec un assistant IA

[AGENTS.md](../AGENTS.md) donne aux assistants l'architecture et les règles du dépôt. Claude Code, Codex, Copilot et Cursor le lisent ; [CLAUDE.md](../CLAUDE.md) y renvoie les versions de Claude Code qui ne lisent que ce nom. Deux skills y ajoutent les procédures :

- [`implement-change`](../.claude/skills/implement-change/SKILL.md) mène un changement jusqu'à la PR, avec tout ce qui doit changer en même temps que le code ;
- [`publish-release`](../.claude/skills/publish-release/SKILL.md) publie une version. Un mainteneur le lance, avec `/publish-release` dans Claude Code ; il s'arrête pour demander l'accord avant le tag et avant la release.

Le skill des utilisateurs, [`aspire-identityserver`](../skills/aspire-identityserver/SKILL.md), fait partie de la doc : la PR qui change l'API publique ou un comportement visible le met à jour.

## Installer les outils et le hook de commit

Une fois par checkout, depuis la racine :

```powershell
pwsh eng/setup.ps1
```

Ce script restaure les outils .NET du manifeste [.config/dotnet-tools.json](../.config/dotnet-tools.json) et configure localement `core.hooksPath=.githooks`. Il refuse de remplacer silencieusement une configuration de hooks déjà différente ou un hook `pre-commit` existant. La configuration Git est locale : chaque collègue doit exécuter le script après le clonage.

Le hook [.githooks/pre-commit](../.githooks/pre-commit) appelle [eng/pre-commit.ps1](../eng/pre-commit.ps1). Il nécessite PowerShell 7 (`pwsh`) accessible dans le PATH, comme les scripts du dépôt.

Pour chaque commit, il sélectionne les fichiers C#/XML ajoutés, modifiés, copiés ou renommés dans l'index Git. Il restaure CSharpier, les formate, puis réindexe ces seuls fichiers. Les fichiers supprimés et les changements sans fichier C#/XML ne nécessitent pas de formatage.

Si un fichier sélectionné contient aussi des changements non indexés, le hook arrête le commit avant de formater. Formate ce fichier, revois les changements puis sélectionne à nouveau les lignes à committer. Le hook ne fusionne pas automatiquement les sélections partielles et ne place pas tes modifications dans un stash.

Une erreur de restauration ou une erreur de syntaxe signalée par CSharpier arrête également le commit.

## Formatage et analyse

```powershell
dotnet tool restore
dotnet csharpier format .
dotnet csharpier check .
dotnet build
```

CSharpier, dans la version fixée par [.config/dotnet-tools.json](../.config/dotnet-tools.json), est le formateur unique des fichiers C# et XML, dont les projets et fichiers MSBuild. [.csharpierrc.json](../.csharpierrc.json) fixe une largeur cible de 100 colonnes et des fins de ligne LF. [.csharpierignore](../.csharpierignore) exclut les sorties de build, les artefacts et le travail temporaire. Le check CI vérifie le dépôt entier, y compris quand le hook local n'a pas été installé.

Meziantou.Analyzer, dans la version de [Directory.Packages.props](../Directory.Packages.props), est une `GlobalPackageReference` privée, appliquée aux projets via Central Package Management. L'analyse s'exécute au build et les avertissements restent traités comme des erreurs. Le package d'analyse n'est pas transmis aux consommateurs NuGet.

La politique se trouve dans [.editorconfig](../.editorconfig) : les règles actives par défaut sont conservées, avec comparaisons, comparateurs, culture et propagation de cancellation explicites. Les règles de nommage fichier/type (`MA0048`) et de longueur des méthodes (`MA0051`) restent des suggestions IDE, car des modèles liés partagent un fichier et les configurations fluides restent linéaires. `MA0004` reste appliquée aux bibliothèques mais est désactivée dans les applications et tests, qui n'ont pas besoin de la convention `ConfigureAwait(false)`.

Pour appliquer des corrections proposées par l'analyseur, `dotnet format analyzers` peut être utilisé sur les diagnostics concernés, puis CSharpier doit être relancé. CSharpier conserve la responsabilité du formatage ; ne lance pas `dotnet format whitespace` en parallèle.

## Exécuter les tests

Les tests distribués exigent un certificat HTTPS de développement **existant et approuvé** : les contrôles de santé des ressources passent en HTTPS. Sur un poste neuf, exécute une fois `dotnet dev-certs https --trust`, ou lance une première fois l'AppHost d'exemple avec `aspire run`, qui prépare ce certificat. Sans lui, le fixture partagé s'arrête dès qu'un contrôle de santé refuse le certificat, avec l'état et les dernières lignes de journal de chaque ressource, au lieu d'attendre la fin du délai de démarrage.

Depuis la racine :

```powershell
dotnet restore
dotnet build
pwsh tests/Aspire.IdentityServer.DistributedTests/bin/Debug/net10.0/playwright.ps1 install chromium
dotnet test --no-build --report-trx --results-directory artifacts/test-results
```

Les tests utilisent [TUnit](https://tunit.dev) sur Microsoft Testing Platform, conformément à l'ADR des outils imposés (OUT-16). Le bloc `test` de [global.json](../global.json) active ce mode de `dotnet test` ; les options sont donc celles de la plateforme (`--report-trx`, `--results-directory`, `--treenode-filter`). Pour un seul projet : `dotnet test --project tests/Aspire.IdentityServer.UnitTests`. Les tests ciblent `net10.0` et `net11.0` ; `--framework net11.0` sélectionne une seule cible. Le dépôt se construit avec SDK 11 et exige aussi le runtime ASP.NET Core 10 pour la suite complète.

Les deux projets suivent la séparation des tests unitaires et distribués (TST-01, TST-02) :

- `Aspire.IdentityServer.UnitTests` construit des modèles d'application en mémoire, sans réseau ni AppHost démarré ;
- `Aspire.IdentityServer.DistributedTests` partage une vraie instance de l'AppHost d'exemple et un navigateur Chromium entre toutes ses classes. Les ports sont randomisés, les ressources doivent devenir saines et chaque parcours navigateur utilise son contexte isolé.

TUnit exécute les tests en parallèle. Un test qui modifie un état global du processus, comme les diagnostics IdentityModel, porte `[NotInParallel]`.

Chaque contexte navigateur valide TLS ; `IgnoreHTTPSErrors` n'est jamais utilisé. Les attentes Playwright partagent un délai de 30 secondes. Chaque contexte enregistre aussi une trace Playwright, conservée seulement si le test échoue : elle est écrite sous `playwright/` dans le dossier de résultats et jointe au rapport. Pour l'ouvrir :

```powershell
pwsh tests/Aspire.IdentityServer.DistributedTests/bin/Debug/net10.0/playwright.ps1 show-trace <fichier.zip>
```

La CI ajoute `--hangdump --hangdump-timeout 5m` : un test bloqué produit un vidage mémoire au lieu d'occuper le runner jusqu'à son délai maximal.

| Couverture | Source |
| --- | --- |
| Issuers et clés de signature différents entre IDP | [ProtocolTests](../tests/Aspire.IdentityServer.DistributedTests/ProtocolTests.cs). |
| Tokens machine, audiences et scopes validés par l'API | ProtocolTests. |
| Plusieurs composants OAuth sortants dans une API | ProtocolTests. |
| Handler `client_credentials` contre le vrai fournisseur (clé et secret), jeton réutilisé, appel partenaire de Sample.Api | ProtocolTests. |
| Cache, demandes simultanées, assertion neuve par tentative, 401, erreurs OAuth et origines du handler `client_credentials` | [ClientCredentialsHandlerTests](../tests/Aspire.IdentityServer.UnitTests/ClientCredentialsHandlerTests.cs). |
| Commandes du tableau de bord : jeton d'un client machine (clé, secret) accepté par l'API, refus d'un client interactif, enregistrements sans secret | [DashboardCommandTests](../tests/Aspire.IdentityServer.DistributedTests/DashboardCommandTests.cs). |
| Mauvaise signature, audience d'assertion, secret ou scope refusé | ProtocolTests. |
| Rejeu d'assertion refusé et client public refusé en client credentials | ProtocolTests. |
| Connexion/déconnexion avec clé, secret et client public | [BrowserTests](../tests/Aspire.IdentityServer.DistributedTests/BrowserTests.cs). |
| Déconnexion directe avec `id_token_hint`, confirmation sans ce jeton, `login_hint`, annulation `access_denied` et retour dans l'application après une annulation, sur la page de connexion comme sur celle du code | BrowserTests et [SimulatedMfaTests](../tests/Aspire.IdentityServer.DistributedTests/SimulatedMfaTests.cs). |
| PAR authentifié par `private_key_jwt` avec le handler OIDC (schéma `par` du sample web) | BrowserTests. |
| Options JWT bearer et OIDC tirées des sections projetées, assertions PAR et échange du code, `RequireScope` | [AuthenticationTests](../tests/Aspire.IdentityServer.UnitTests/AuthenticationTests.cs). |
| Package Testing : jetons utilisateur par le vrai parcours code + PKCE sans navigateur (clé, secret, client public), jetons machine, options résolues et refus des noms inconnus | [TestingHelpersTests](../tests/Aspire.IdentityServer.DistributedTests/TestingHelpersTests.cs). |
| SPA sans dépendance : code et UserInfo en CORS ; déconnexion back-channel avec `sid` | BrowserTests. |
| Durée de vie d'un jeton par client, clé de signature générée par l'AppHost | ProtocolTests. |
| Durées de vie, origines CORS, redirect URIs littérales, URI de déconnexion et clé de signature dans l'environnement du fournisseur | [ProviderOptionsTests](../tests/Aspire.IdentityServer.UnitTests/ProviderOptionsTests.cs). |
| Sessions A/B coexistantes et indépendantes | BrowserTests. |
| Vérificateur PKCE absent ou incorrect | BrowserTests. |
| Clés privées conservées comme références secrètes et absentes de la configuration IDP | [ProjectionTests](../tests/Aspire.IdentityServer.UnitTests/ProjectionTests.cs). |
| Scopes inconnus, champs absents et collisions de projections | ProjectionTests. |
| Claims de profil, scopes d'identité, `offline_access` et délégation : règles d'enregistrement et contrat | [RegistrationRuleTests](../tests/Aspire.IdentityServer.UnitTests/RegistrationRuleTests.cs). |
| Claims de profil multi-valeurs, refresh token renouvelant un jeton échangeable, délégation `FromMachineClient` acceptée par l'API et scope explicite exigé | [TokenExchangeTests](../tests/Aspire.IdentityServer.DistributedTests/TokenExchangeTests.cs). |
| Scopes d'identité sélectionnant les claims de l'access token de connexion | TokenExchangeTests. |
| `max_age` et `auth_time` signé avec le handler OIDC de .NET 10 et .NET 11 | BrowserTests. |
| Champs de la projection standard choisis au démarrage, quel que soit l'ordre de déclaration | ProjectionTests. |
| Échange entre deux IdP : confiance explicite, sujet sans collision, API cible ; refus de la confiance inverse, d'un client source d'un autre IdP, d'un jeton machine, d'une audience ou d'un scope hors politique, d'un jeton modifié et d'une clé jamais publiée | TokenExchangeTests. |

À chaque PR, la CI exécute cette suite complète sous Windows et Linux, puis le pack et le smoke test ; macOS n'en fait pas partie. Elle ne prouve pas la compatibilité d'un BFF tiers ni d'un cluster.

## Construire et vérifier les packages

```powershell
pwsh eng/pack.ps1
pwsh eng/package-smoke.ps1
```

`pack.ps1` construit en Release les cinq archives et leurs symboles `.snupkg` dans `artifacts/packages`, et vérifie qu'elles ne contiennent pas d'assemblies tierces. Hosting, Client, Authentication et Testing embarquent leur documentation XML pour l'IntelliSense des consommateurs. La validation compare l'API de chaque package à la dernière version publiée (`PackageValidationBaselineVersion`, dans `Directory.Build.props`). Une rupture non voulue fait échouer le pack. Après chaque publication, elle passe à la version publiée : `eng/check-docs.ps1` exige la dernière version datée du CHANGELOG.

Deux pratiques restent à décider : une SBOM (`Microsoft.Sbom.Targets`, nouvel outil à inscrire d'abord dans les ADR selon OUT-26) et une attestation de provenance, que GitHub propose aux dépôts publics. Les dépendances sont des références NuGet normales, restaurées depuis leurs packages d'origine.

`package-smoke.ps1` vérifie successivement les cibles `net10.0` et `net11.0`, chacune avec sa famille de SDK. `-TargetFramework net11.0` limite le contrôle à une cible. Chaque passage crée un AppHost temporaire et un cache NuGet isolé, environ 700 Mo par cible, et les efface à la fin, même après un échec. `-KeepConsumers` les garde et affiche leur emplacement. Il consomme les vrais packages avec la version plancher d'Aspire, vérifie le dossier du fournisseur, refuse un AppHost en `Production`, démarre un fournisseur et obtient des tokens avec des assertions JWT. Un second projet, de test, référence cet AppHost et démarre le fournisseur par `DistributedApplicationTestingBuilder`. Le succès contient :

```text
PACKAGE_SMOKE_OK: packaged provider authenticated generated, imported and deferred Base64 JWK clients plus legacy PEM.
PACKAGE_TEST_CONSUMER_OK: a test project started the packaged provider through DistributedApplicationTestingBuilder, obtained client and user tokens with the Testing package and validated them with the Authentication package.
```

Sans `-Version`, les deux scripts prennent la version de `Directory.Build.props`. Ils acceptent le même paramètre `-Version`. Pour vérifier une version différente, utilise la même valeur dans les deux commandes. Ne remplace pas une version déjà publiée : une version NuGet publiée est destinée à rester immuable.

Le build local du consommateur copie dans son dossier runtime la seule fermeture du paquet Runtime, restaurée depuis NuGet, et écrit son `deps.json` ; le smoke test le vérifie. Ce dossier contient des bibliothèques tierces et ne doit pas être redistribué comme si elles relevaient de la licence MIT du projet.

Le README est embarqué dans les packages ; les pages `docs/` restent dans le dépôt. Ses liens sont absolus : nuget.org, qui l'affiche, retire les liens relatifs. `eng/check-docs.ps1` le vérifie.

## CI et publication

Le [workflow GitHub Actions](../.github/workflows/ci.yml) déclenche la validation à l'ouverture d'une PR, à chaque nouveau commit sur celle-ci, à sa réouverture et lorsqu'elle devient prête à être revue. Toutes les branches cibles sont couvertes, y compris les PR en brouillon. La CI tourne aussi sur les pushes vers `main` et peut être lancée manuellement depuis l'onglet Actions. Un nouveau lancement sur la même PR ou branche annule le précédent encore en cours.

Les étapes du pipeline sont centralisées dans [pipelines/build/action.yml](../pipelines/build/action.yml). GitHub impose de conserver le fichier de déclenchement dans `.github/workflows` ; celui-ci ne contient que les événements, les permissions, le choix du runner et l'appel de l'action locale `./pipelines/build` après le checkout.

La CI tourne sur `windows-latest` et `ubuntu-latest`, avec un délai maximal de 25 minutes ; macOS n'en fait pas partie. Le pipeline prend le SDK de [global.json](../global.json), prépare et approuve le certificat HTTPS, restaure les dépendances en mode verrouillé (`--locked-mode`, fichiers `packages.lock.json` versionnés selon OUT-25), restaure les outils, vérifie le formatage CSharpier, compile avec les analyseurs, installe le seul shell headless de Chromium, exécute les tests sur .NET 10 et .NET 11, construit les packages multi cibles et les vérifie pour chaque framework dans deux consommateurs indépendants : un AppHost et un projet de test qui le démarre par `DistributedApplicationTestingBuilder`. Les paquets NuGet et Chromium sont mis en cache entre deux exécutions. Il archive les résultats de tests et les packages disponibles sous `packages-and-test-results`, même si une étape précédente a échoué. Le token du workflow dispose uniquement du droit de lecture du contenu du dépôt.

Sur le runner Windows temporaire, le certificat public est exporté puis approuvé dans `LocalMachine/Root`, et la confiance est vérifiée sans fenêtre interactive. Sur Linux, il rejoint le magasin système d'OpenSSL et la base NSS lue par Chromium. Ce traitement CI ne doit pas être nécessaire pour lancer les exemples sur un poste où le certificat a déjà été approuvé.

Les étapes qui démarrent un AppHost fixent `ASPIRE_CONTAINER_RUNTIME=docker`. Sans ce réglage, Aspire 17 interroge aussi `wslc` à chaque démarrage, même sans conteneur, ce qui peut démarrer une machine virtuelle WSL. Sur certains runners Windows de GitHub, toute la machine se fige alors : le job s'arrête à son délai maximal, sans journal ni archive. GitHub [suit ce défaut](https://github.com/actions/runner-images/issues/14938), et Aspire [applique le même réglage à sa propre CI](https://github.com/microsoft/aspire/pull/21608).

Le workflow de CI ne publie pas sur NuGet. Un [workflow distinct](../.github/workflows/publish.yml) publie à partir d'un tag SemVer, après sa propre validation complète. Il reprend les étapes de `pipelines/build`, récupère leurs archives dans `pipelines/publish`, puis vérifie leur installation depuis nuget.org. Consulte [le guide de publication](publication.md) pour la configuration OIDC et la procédure par tag.

La présence d'une archive GitHub Actions ne signifie pas que le package existe sur nuget.org. Vérifie séparément le résultat du run et celui d'une publication.

### Compatibilité hebdomadaire

Le [workflow `compatibility`](../.github/workflows/compatibility.yml) tourne chaque lundi et à la demande, hors du budget des PR. Sur Windows, il construit la solution avec le MSBuild de Visual Studio, qui exécute sur .NET Framework la tâche inline et `ResolvePackageDependencies` du dossier du fournisseur, puis vérifie ce dossier pour les deux frameworks. Sur Linux, il installe la préversion du SDK suivant quand elle existe et construit l'AppHost d'exemple avec elle, pour voir venir un retrait de ces tâches avant que Renovate ne propose la nouvelle famille. Sans préversion publiée, le job l'indique et ne vérifie rien.

### Messages de commit

Le job `commits` de la CI vérifie, sur chaque PR, les messages de ses commits et son titre avec [commitlint](https://commitlint.js.org) et `@commitlint/config-conventional` (OUT-08, TST-11). Les versions exactes sont dans [package.json](../package.json) et `package-lock.json`. Le titre de PR devenant le message d'une fusion en squash, autoriser seulement ce mode de fusion dans les paramètres du dépôt garantit un historique conforme. En local :

```powershell
npm ci --ignore-scripts
npx commitlint --from origin/main --to HEAD
```

### Version et CHANGELOG

`Version` dans [Directory.Build.props](../Directory.Build.props) désigne toujours la **prochaine** version, et le [CHANGELOG](../CHANGELOG.md) a une entrée `## <version> - Unreleased`. La CI refuse une branche dont la version est déjà publiée sur nuget.org, et un tag dont l'entrée n'est pas datée (`## <version> - AAAA-MM-JJ`). Voir [la publication](publication.md).

### Mises à jour avec Renovate

Le [workflow Renovate](../.github/workflows/renovate.yml) exécute l'action [pipelines/renovate/action.yml](../pipelines/renovate/action.yml) chaque lundi à vendredi à 05:17 UTC. Il peut aussi être lancé depuis l'onglet Actions et tourne lorsqu'une modification de sa configuration arrive sur `main`. Il reprend également après la réussite du workflow `build-test-pack` d'une PR issue d'une branche `renovate/` du même dépôt. Il exécute toujours le code de `main`.

La politique figure dans [renovate.json](../renovate.json). Elle couvre les packages NuGet centralisés et leurs fichiers de verrouillage, les SDK MSBuild, `global.json`, les outils .NET et les actions GitHub épinglées, y compris celles de `pipelines/`. Les scripts lisent les versions de packages dans [Directory.Build.props](../Directory.Build.props) et [Directory.Packages.props](../Directory.Packages.props). Le SDK de `global.json` reste sur la famille 11, et le SDK 10 que les pipelines installent pour les tests et consommateurs `net10.0` reste sur la famille 10. Les packages ASP.NET Core et les références `Microsoft.Extensions` conditionnées par framework sont maintenus séparément dans les familles 10 et 11 selon le framework cible.

Renovate ouvre au maximum trois PR simultanées et deux nouvelles PR par heure. Les versions majeures, les mises à jour du plancher `Aspire.Hosting` et celles d'OpenTelemetry nécessitent une approbation dans son issue « Dependency Dashboard ». Le fournisseur référence une version d'OpenTelemetry plus récente que celle qu'`Aspire.Hosting` exige : elle devient la version résolue dans chaque AppHost consommateur. Les PR déclenchent la CI habituelle et sont fusionnées automatiquement par Renovate une fois leur branche à jour et tous les contrôles réussis (`automerge: true`, `platformAutomerge: false`, `ignoreTests: false`). Sans résultat de CI, ou si des contrôles sont en attente ou en échec, Renovate attend. La fusion automatique native de GitHub reste désactivée : c'est Renovate qui vérifie les contrôles, puis fusionne. Chaque passage fusionne au plus une PR ; les autres sont rebasées et retestées avant le passage suivant.

L'exécution utilise Node.js 26 et le SDK .NET de `global.json` sur le runner GitHub Ubuntu, sans Docker. La version de Renovate est fixée dans l'action et est elle-même suivie pour les mises à jour.

Le secret Actions `RENOVATE_TOKEN` contient un jeton GitHub limité à `thedotside/aspire-identityserver`. Il dispose des droits de lecture/écriture sur Contents, Pull requests, Issues, Commit statuses et Workflows, ainsi que de la lecture de Metadata et Dependabot alerts. Aucun droit d'organisation n'est accordé au jeton de ce pipeline. Utiliser ce jeton dédié permet aux PR de Renovate de déclencher les workflows de validation. Choisir une validité annuelle et renouveler le secret avant l'expiration du jeton, sans enregistrer sa valeur dans le dépôt ni dans les logs.

### Préparation d'une publication

La procédure est dans [Publier depuis main](publication.md#publier-depuis-main). Le pipeline refait le build, les tests, le pack et le smoke test sur le commit du tag, vérifie l'identité des archives, puis les consomme depuis nuget.org. Avant de poser le tag, relis ce qu'il ne juge pas : le numéro choisi, l'entrée du CHANGELOG, la doc des changements et les [notices tierces](../THIRD-PARTY-NOTICES.md).

Les identités GitHub et NuGet sont distinctes ; transférer un dépôt ne transfère pas automatiquement la propriété des packages.

## Dépannage

| Symptôme | Cause probable / vérification |
| --- | --- |
| `The bundled identity server is missing` | Construire l'AppHost ; vérifier `bin/.../identityserver/Aspire.IdentityServer.Server.dll`. En référence projet, vérifier l'import du `.targets`. Si `RuntimeDirectory` est fourni, vérifier son chemin et ses dépendances. |
| Certificat HTTPS non approuvé | Exécuter `dotnet dev-certs https --trust`, accepter la demande du système, puis relancer les processus concernés. Ne désactive pas la validation TLS pour faire passer les tests. |
| `The HTTPS health check of '…' rejects the development certificate` | Même cause, détectée au démarrage des tests distribués ; approuver le certificat puis relancer. |
| `The sample AppHost did not become healthy before the startup timeout` | Lire l'état, les contrôles de santé et les journaux de chaque ressource joints au message. |
| Confirmation de certificat bloquée dans la CI | Vérifier l'étape `Prepare HTTPS` du workflow et utiliser son traitement non interactif sur le runner Windows temporaire. |
| Job Windows hébergé par GitHub figé jusqu'à son délai maximal, sans journal | Aspire 17 interroge `wslc`, ce qui peut démarrer une machine virtuelle WSL. Fixer `ASPIRE_CONTAINER_RUNTIME=docker` dans l'environnement du job ; Docker n'a pas besoin de tourner si l'AppHost ne déclare aucun conteneur. |
| `Executable doesn't exist` pour Chromium | Exécuter le script Playwright généré après `dotnet build`, avec `install chromium`. |
| `must use declared API scopes` | Déclarer les scopes sur une ressource du même IDP ; vérifier leur casse. |
| `Machine client ... requires authentication and API scopes only` | Ajouter une méthode de credentials ; retirer les scopes d'identité du client machine. |
| `needs an openid scope and a redirect URI` | Compléter le client interactif et vérifier le callback de son handler. |
| `Public client '…' must use PKCE` | Garder PKCE activé côté enregistrement et côté consommateur. |
| `Client authentication is already configured` | Choisir une seule méthode de credentials par client, ou créer un autre client. |
| `has no PrivateKeyPem to project` | Une projection explicite demande une clé que le client n'a pas ; vérifier sa méthode d'authentification. |
| `Configuration key ... is already assigned` | Donner des sections distinctes aux projections de clients ; voir [les collisions](projections.md). |
| `invalid_client` avec clé privée | Vérifier la paire privée/JWK, le `kid`, le client ID et l'audience d'assertion, qui doit être l'issuer ; créer une assertion neuve. |
| Assertion acceptée une fois puis refusée | Ne pas réutiliser l'assertion ; le `jti` protège contre le rejeu. |
| Token refusé par une API | Vérifier issuer, audience et scope. Une assertion client n'est pas un token d'accès API. |
| Connexion mélangeant les IDP | Séparer schémas, cookies et chemins de callback ; vérifier les sections projetées. |
| Client public récupérant un ancien secret | Une projection absente n'efface pas un ancien `appsettings` ; retirer le credential du fichier et utiliser la méthode `none`. |
| Le PEM est un chemin ou contient les caractères littéraux `\n` | Fournir le contenu PEM réel ; le binding ne lit pas un fichier ni ne convertit une chaîne arbitraire de caractères échappés. |
| Consommateur en attente | Vérifier que l'IDP est sain via `/health` et ses logs, sans y afficher les credentials. |
| Publication Aspire refusée | Limite volontaire : déclarer le fournisseur dans `if (builder.ExecutionContext.IsRunMode)`, voir [le démarrage](demarrage.md#environnement-de-lapphost-et-publication). |
| `runs only in an AppHost started in Development or Testing` | Lancer l'AppHost avec son profil, ou définir `DOTNET_ENVIRONMENT=Development`. |
| Session perdue après redémarrage | État et Data Protection éphémères, comportement prévu. La clé de signature, elle, est conservée pendant l'exécution de l'AppHost : les jetons émis restent valides. |

## Licence et contributions

Le code original est MIT. Duende et les autres dépendances gardent leurs licences respectives. Les archives du projet contiennent seulement ses assemblies ; les droits de distribution d'une application assemblée avec les dépendances relèvent de leurs propres termes. Consulte [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md).

Préserve les contrôles réels des protocoles, les endpoints différés et les références de paramètres secrets. Les clés, secrets, tokens et traces de test ne doivent pas entrer dans les fichiers suivis. Les dossiers `artifacts`, `work`, `bin` et `obj` sont ignorés.

L'API de configuration des certificats Aspire utilisée par Hosting est expérimentale (`ASPIRECERTIFICATES001`). Après une mise à jour Aspire ou une modification de packaging, exécute build, tests, pack et smoke. Un temps de démarrage mesuré pour l'AppHost ne constitue pas un benchmark comparatif avec Keycloak.
