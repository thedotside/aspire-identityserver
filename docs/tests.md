# Tests d'intégration des consommateurs

[Documentation](README.md) · [Intégration](integration.md) · [Référence](reference.md)

Le package facultatif `TheDotSide.Aspire.IdentityServer.Testing` aide les projets de test qui démarrent un AppHost avec `DistributedApplicationTestingBuilder`. Il obtient des jetons auprès des vrais endpoints du fournisseur : la connexion d'un utilisateur passe par authorization code + PKCE et le formulaire de connexion du fournisseur, jamais par un grant mot de passe.

```xml
<PackageReference Include="Aspire.Hosting.Testing" Version="17.0.0" />
<PackageReference Include="TheDotSide.Aspire.IdentityServer.Testing" Version="11.7.0" />
```

Les extensions sont dans l'espace de noms `Aspire.Hosting.Testing`, déjà importé par ces tests. Elles s'appliquent à une `DistributedApplication` démarrée, après que le fournisseur est sain.

## Jetons d'un utilisateur de test

```csharp
using System.Net.Http.Headers;
using Aspire.Hosting.Testing;

await using var builder = await DistributedApplicationTestingBuilder.CreateAsync<Projects.AppHost>();
await using var app = await builder.BuildAsync();
await app.StartAsync();
await app.ResourceNotifications.WaitForResourceHealthyAsync("idp");

var alice = await app.GetUserTokensAsync("idp", "web", "alice");
using var api = app.CreateHttpClient("api", "https");
api.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", alice.AccessToken);
```

`GetUserTokensAsync(provider, clientId, username, scope?, acrValues?)` :

1. lit le mot de passe du paramètre secret de l'utilisateur dans l'AppHost ;
2. envoie une demande d'autorisation avec PKCE `S256`, `state` et `nonce`, vers la première redirect URI du client ;
3. remplit le formulaire de connexion du fournisseur, avec son jeton antiforgery, dans une session de cookies propre à l'appel ;
4. lit le code sur la redirection vers le callback, sans appeler l'application cliente, qui n'a donc pas besoin de tourner ;
5. vérifie `state` et l'issuer de la réponse (RFC 9207), puis échange le code avec l'authentification du client : clé privée, secret ou client public.

Le résultat `IdentityTokens` contient `AccessToken`, `IdToken`, `RefreshToken` (avec `offline_access`), `Scope`, `TokenType` et `ExpiresIn`. Sans `scope`, le client demande tous les scopes qui lui sont enregistrés.

Avec `acrValues`, la demande d'autorisation porte `acr_values`. Si le fournisseur demande le code de sa [MFA simulée](fournisseurs.md#mfa-simulée), l'helper saisit le code déclaré dans l'AppHost, puis les jetons portent le niveau dans `acr` :

```csharp
var alice = await app.GetUserTokensAsync("idp", "web", "alice", acrValues: "urn:exemple:loa:mfa");
```

Une valeur que le fournisseur ne déclare pas passe telle quelle, comme avec un vrai client : le jeton n'a pas de claim `acr`. Un code refusé lève `InvalidOperationException`.

## Jetons d'un compte créé par inscription

Sur un fournisseur déclaré avec [`WithSignUp`](fournisseurs.md#inscription-promptcreate), `GetSignUpTokensAsync` crée un compte par la page d'inscription, comme le fait `prompt=create` dans un navigateur, puis rend ses jetons :

```csharp
var ada = await app.GetSignUpTokensAsync(
    "idp", "web", $"ada-{Guid.NewGuid():N}", "Passw0rd!",
    new Dictionary<string, string>
    {
        ["email"] = "ada@example.test",
        ["given_name"] = "Ada",
        ["family_name"] = "Lovelace",
    });
```

`GetSignUpTokensAsync(provider, clientId, username, password, claims?, scope?, acrValues?)` suit le parcours de `GetUserTokensAsync`, avec `prompt=create` : il remplit le formulaire de création, saisit le code de la [MFA simulée](fournisseurs.md#mfa-simulée) si le fournisseur le demande, puis échange le code. Le fournisseur donne au compte un `sub` aléatoire, à lire dans les jetons rendus.

- Les clés de `claims` sont exactement les claims du formulaire : un claim manquant ou non déclaré lève `ArgumentException`, qui le nomme.
- Le scope demandé, par défaut tous ceux du client, doit inclure `openid` : sinon `ArgumentException`, avant toute requête. Une réponse sans ID token lève `InvalidOperationException`, puisque seul cet ID token confirme l'inscription.
- Un fournisseur sans `WithSignUp` lève `InvalidOperationException`. Un refus de la page, par exemple un identifiant déjà pris, lève aussi `InvalidOperationException`, avec le message de la page.
- Les comptes créés vivent autant que l'AppHost partagé par les tests : donne à chaque test son propre identifiant, par exemple avec un `Guid`.
- `GetUserTokensAsync` lit les mots de passe dans l'AppHost, qui ne connaît pas ces comptes. Pour un nouveau jeton, utilise le refresh token rendu (avec `offline_access`), ou la page de connexion dans un navigateur.

## Jetons d'un client machine et options

`GetClientCredentialsTokensAsync(provider, clientId, scope?)` demande un jeton `client_credentials`. `GetIdentityClientOptionsAsync(provider, clientId)` retourne les `IdentityClientOptions` du client, avec ses credentials résolus, comme la projection standard les fournit : pratique pour configurer un `HttpClient` de test avec `AddClientCredentialsHandler` ou `AddTokenExchangeHandler`.

Un nom de fournisseur, de client ou d'utilisateur inconnu, ou un client du mauvais type, lève `ArgumentException`. Un refus du token endpoint lève `TokenEndpointException`, dérivée d'`HttpRequestException`. Sa propriété `Error` porte le code OAuth : un test peut ainsi vérifier un refus, par exemple `invalid_scope` pour un scope que le client n'a pas. Avant `11.7.0`, seul le message d'une `HttpRequestException` portait ce code.

## Limites

- Le formulaire de connexion lu est celui du runtime de la même version : garde `Testing` aligné sur `Hosting`.
- Le package sert aux tests locaux contre ce fournisseur de développement, pas contre un fournisseur de production.
- Les parcours qui dépendent d'un navigateur (cookies de l'application, déconnexion, iframes) restent l'affaire de Playwright, comme dans les tests de ce dépôt.
