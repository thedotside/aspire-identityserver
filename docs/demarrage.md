# Démarrage

[Documentation](README.md) · [Suite : fournisseurs](fournisseurs.md)

## Prérequis

- Pour consommer les packages : SDK 10 avec une application `net10.0`, ou SDK 11 avec une application `net11.0`. Les deux cibles sont conservées dans les mêmes packages ; voir [la compatibilité](compatibilite-dotnet.md).
- Aspire `17.0.0` ou ultérieur. Un AppHost resté en Aspire 13.6.5 utilise la version `11.1.0` des packages et [sa documentation](https://github.com/thedotside/aspire-identityserver/tree/11.1.0/docs).
- Certificat HTTPS de développement approuvé sur la machine.
- Pour construire ce dépôt : le SDK .NET 11 demandé par [global.json](../global.json), le runtime ASP.NET Core .NET 10 pour exécuter aussi les tests `net10.0`, PowerShell 7 pour les scripts `eng/*.ps1` et Chromium installé par Playwright pour les tests navigateur.

Le fournisseur exécute **Duende IdentityServer**, sous la [licence de Duende Software](https://duendesoftware.com/license), distincte de la licence MIT de ce dépôt. Son usage gratuit est limité au développement, aux tests et à l'évaluation internes : lis cette licence avant d'installer les packages, et n'utilise jamais ce fournisseur en production. Voir les [notices tierces](../THIRD-PARTY-NOTICES.md).

Les IDP et applications exemples démarrent comme des processus .NET. Docker et une base de données ne sont pas nécessaires. La CI exécute la validation complète sous Windows et Linux. Voir [le développement](developpement.md#exécuter-les-tests).

## Lancer les exemples du dépôt

Depuis la racine :

```powershell
dotnet dev-certs https --trust
dotnet restore
dotnet build
dotnet run --project samples/Sample.AppHost --framework net10.0
```

Sous Windows, approuve la fenêtre de confirmation du certificat si elle apparaît. La CI sans bureau dispose d'une préparation distincte dans le workflow du dépôt.

Utilise `--framework net11.0` pour lancer les exemples sous .NET 11. Le choix est obligatoire pour les projets exécutables qui ciblent plusieurs frameworks.

Dans le dashboard Aspire, les commandes d'un fournisseur (« Show registrations », « Request a client token ») affichent ses enregistrements et un jeton prêt à l'emploi pour un client machine. Ouvre ensuite la ressource `web`. Sa page propose cinq connexions :

| Parcours | Fournisseur | Authentification du client | Particularité |
| --- | --- | --- | --- |
| `a` | `idp-a` | `private_key_jwt` | « Create an account » ouvre la page d'inscription. |
| `b` | `idp-b` | Secret | Second fournisseur, avec le même client ID `web`. |
| `public` | `idp-a` | Aucune | Client public. |
| `par` | `idp-a` | `private_key_jwt` | Demande d'autorisation poussée (PAR). |
| `mfa` | `idp-a` | `private_key_jwt` | Demande le second facteur simulé : code `111111`. |

Tous utilisent PKCE. L'adresse `/spa/` du même site ouvre une SPA sans dépendance, qui échange elle-même son code.

Le compte de démonstration est `alice` / `alice`. Le nom affiché est `Alice A` ou `Alice B` suivant le fournisseur. Ces identifiants sont exclusivement destinés au sample local.

L'AppHost déclare aussi des clients machine, dont deux que l'API utilise pour ses appels sortants et d'autres qui montrent le [Token Exchange](token-exchange.md). Voir [Sample.AppHost](../samples/Sample.AppHost/Program.cs), [Sample.Web](../samples/Sample.Web/Program.cs) et [Sample.Api](../samples/Sample.Api/Program.cs).

## Installer dans une autre solution

```powershell
dotnet add MonAppHost/MonAppHost.csproj package TheDotSide.Aspire.IdentityServer.Hosting
```

La commande installe la dernière version publiée sur nuget.org. `Hosting` installe `Runtime` comme dépendance. Ajoute les packages facultatifs aux projets qui en ont besoin :

| Projet | Package |
| --- | --- |
| API ou site ASP.NET Core | `TheDotSide.Aspire.IdentityServer.Authentication`, pour [configurer JWT bearer et OpenID Connect](integration.md). |
| Service qui demande des jetons pour ses appels sortants | `TheDotSide.Aspire.IdentityServer.Client`, pour les [handlers HTTP et les assertions](integration.md). |
| Projet de test qui démarre l'AppHost | `TheDotSide.Aspire.IdentityServer.Testing`, pour les [tests d'intégration](tests.md). |

Garde tous ces packages à la même version : un `Runtime` d'un autre contrat que `Hosting` refuse de démarrer. Avec Central Package Management, déclare les versions dans `Directory.Packages.props` et les références sans version dans les projets.

### Avec un assistant IA

Le skill [`aspire-identityserver`](../skills/aspire-identityserver/SKILL.md) apprend à ton assistant à faire ce travail : packages, déclaration dans l'AppHost, configuration des services, tests avec de vrais jetons, erreurs courantes. Installe-le depuis la racine de ta solution :

```powershell
npx skills add thedotside/aspire-identityserver --skill aspire-identityserver
```

L'outil [`skills`](https://github.com/vercel-labs/skills) copie le dossier là où ton assistant le lit : Claude Code, GitHub Copilot, Cursor, Codex. `npx skills update` le met à jour. Sans cet outil, copie toi-même le dossier `skills/aspire-identityserver` du dépôt, dans `.claude/skills/` pour Claude Code et Copilot, ou dans `.agents/skills/` pour Codex, Cursor et Copilot.

Demande ensuite le résultat que tu veux, par exemple : « Protège notre API avec un fournisseur OAuth local et teste-la avec de vrais jetons. »

### Essayer une version avant sa publication

Depuis une copie de ce dépôt, construis les archives :

```powershell
pwsh eng/pack.ps1
```

Depuis la solution consommatrice, ajoute le répertoire `artifacts/packages` de cette copie comme source, avec son chemin réel, puis installe le package :

```powershell
dotnet nuget add source "C:/chemin/aspire-identityserver/artifacts/packages" --name aspire-identityserver-local
dotnet add MonAppHost/MonAppHost.csproj package TheDotSide.Aspire.IdentityServer.Hosting
```

Le dépôt porte toujours le numéro de la prochaine version : c'est donc elle que NuGet choisit.

## Forme du projet AppHost

Pour une solution indépendante sans Central Package Management, voici le modèle utilisé par le smoke test :

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <OutputType>Exe</OutputType>
    <ImplicitUsings>enable</ImplicitUsings>
    <Nullable>enable</Nullable>
    <IsAspireHost>true</IsAspireHost>
    <AspireUseCliBundle>true</AspireUseCliBundle>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Aspire.Hosting.AppHost" Version="17.0.0" />
    <PackageReference Include="TheDotSide.Aspire.IdentityServer.Hosting" Version="11.6.1" />
  </ItemGroup>
</Project>
```

Ce modèle porte le numéro de version du dépôt. Si [nuget.org](https://www.nuget.org/packages/TheDotSide.Aspire.IdentityServer.Hosting) ne propose pas encore cette version, mets la dernière publiée.

`AspireUseCliBundle` fournit les outils Aspire nécessaires au lancement. Si l'AppHost orchestre aussi des projets .NET, ajoute `Aspire.Hosting.Dotnet`, à la même version qu'Aspire, pour les déclarer avec `AddDotnetProject`. Voir le [guide de migration Aspire](https://aspire.dev/integrations/dotnet/migrate-dotnet-project-resource/).

Le même modèle fonctionne avec `<TargetFramework>net11.0</TargetFramework>` et le SDK .NET 11. NuGet sélectionne l'assembly correspondant au framework du consommateur.

## Premier fournisseur et client machine

Ce `Program.cs` démarre un fournisseur avec une ressource API et un client machine :

```csharp
var builder = DistributedApplication.CreateBuilder(args);
var idp = builder.AddIdentityServer("idp");
idp.AddApiResource("orders-api").WithScopes("orders.read");
var worker = idp.AddClientCredentialsClient("worker")
    .WithGeneratedPrivateKeyJwt()
    .WithScopes("orders.read");

builder.Build().Run();
```

Il enregistre le client mais ne demande pas de token. La [page d'intégration](integration.md) montre comment un consommateur le fait.

Si une ressource `api` existe déjà dans cet AppHost :

```csharp
api.WithIdentityClient(worker, "Integrations:Orders:OAuth");
```

La projection attend que le fournisseur soit sain et transmet ses paramètres au processus consommateur. Elle ne configure pas le middleware d'authentification de l'application.

## Environnement de l'AppHost et publication

`AddIdentityServer()` n'accepte qu'un AppHost démarré en `Development` ou `Testing`. Le profil `launchSettings.json` d'un AppHost Aspire fixe déjà `Development` ; un AppHost lancé autrement, par son binaire, un script ou la CI, doit définir `DOTNET_ENVIRONMENT`. Le fournisseur reçoit ce nom réel, refuse lui aussi tout autre environnement et journalise un avertissement à chaque démarrage.

`aspire publish` échoue dès qu'un fournisseur est déclaré. Pour garder un AppHost publiable, déclare le fournisseur et ses projections seulement en mode exécution. En publication, les consommateurs reçoivent la configuration du fournisseur réel par leurs propres paramètres ; voir [Kubernetes](kubernetes.md).

```csharp
if (builder.ExecutionContext.IsRunMode)
{
    var idp = builder.AddIdentityServer("idp");
    idp.AddApiResource("orders-api").WithScopes("orders.read");
    var worker = idp.AddClientCredentialsClient("worker")
        .WithGeneratedPrivateKeyJwt()
        .WithScopes("orders.read");
    api.WithIdentityClient(worker, "Integrations:Orders:OAuth");
}
```

## Préparation du runtime

Au build, `Hosting` copie dans `identityserver`, à côté de l'AppHost, les seules assemblies de la fermeture du paquet `Runtime`, dans les versions que NuGet a résolues pour ce projet, avec un `deps.json` qui donne leurs versions à l'hôte .NET. Les projets de test bénéficient du même mécanisme. La [décision 0001](decisions/0001-dossier-runtime-du-fournisseur.md) en donne les raisons et les limites. `AddIdentityServer()` y démarre `Aspire.IdentityServer.Server.dll` avec l'hôte `dotnet` du runtime qui exécute l'AppHost, et non le premier `dotnet` du PATH : un poste peut avoir plusieurs installations de .NET. À défaut, il utilise `DOTNET_HOST_PATH`, puis le PATH.

Il n'y a pas de publication manuelle du serveur à effectuer avec les packages. Les références projet du dépôt importent explicitement le fichier `.targets`, car une référence projet n'importe pas les assets `buildTransitive` d'un package.

Si le runtime est introuvable, consulte [le dépannage](developpement.md) et [RuntimeDirectory](fournisseurs.md).
