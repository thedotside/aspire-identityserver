---
name: aspire-identityserver
description: Use when a .NET Aspire solution needs a local OAuth 2.0 or OpenID Connect provider for development or integration tests, for example to protect an API with scopes, sign users in to a web application or give a worker its own tokens, and when code or errors mention TheDotSide.Aspire.IdentityServer, AddIdentityServer, WithIdentityClient, WithIdentityApiResource, AddClientCredentialsHandler or GetUserTokensAsync.
license: MIT
compatibility: Requires Aspire 17.0 or later, and the .NET 10 or .NET 11 SDK.
---

# Aspire IdentityServer

The packages `TheDotSide.Aspire.IdentityServer.*` run a real OAuth 2.0 / OpenID Connect provider (Duende IdentityServer, in memory) as a resource of the AppHost. The AppHost declares users, APIs and clients, and writes the settings of each service in a configuration section. The services keep the authentication code of production: only the values of the section change.

## Before you start

- **Development and tests only.** Declare the provider inside `if (builder.ExecutionContext.IsRunMode)`: `aspire publish` refuses an AppHost that declares it.
- **Licence.** Duende IdentityServer is free for development, testing and internal evaluation only. When you add the packages, tell the user, with the link: https://duendesoftware.com/license.
- **Version.** `dotnet add <project> package <name>` takes the latest version, with central package management too. Give every package the same version. An AppHost on Aspire 13.6 needs version `11.1.0` and [its documentation](https://github.com/thedotside/aspire-identityserver/tree/11.1.0/docs).

| Project | Package |
| --- | --- |
| AppHost | `TheDotSide.Aspire.IdentityServer.Hosting` |
| API or web application (ASP.NET Core) | `TheDotSide.Aspire.IdentityServer.Authentication` |
| Service that calls a protected API | `TheDotSide.Aspire.IdentityServer.Client` |
| Tests that start the AppHost | `TheDotSide.Aspire.IdentityServer.Testing` |

## 1. Declare the provider in the AppHost

`api`, `worker` and `web` are resources that the AppHost already has. Declare only the clients that the solution needs.

```csharp
if (builder.ExecutionContext.IsRunMode)
{
    var idp = builder.AddIdentityServer("idp").WithTestUser("alice", "alice", "Alice");

    // The audience of the API, with its scopes.
    var orders = idp.AddApiResource("orders-api").WithScopes("orders.read", "orders.write");
    api.WithIdentityApiResource(orders, "Authentication:Inbound");

    // A service that calls the API in its own name.
    var ordersReader = idp.AddClientCredentialsClient("worker")
        .WithGeneratedPrivateKeyJwt()
        .WithScopes("orders.read");
    worker.WithIdentityClient(ordersReader, "Orders:OAuth");

    // A web application that signs users in.
    var signIn = idp.AddAuthorizationCodeClient("web")
        .WithGeneratedPrivateKeyJwt()
        .WithScopes("openid", "profile", "orders.read", "orders.write")
        .WithRedirectUri(web.GetEndpoint("https"), "/signin-oidc")
        .WithPostLogoutRedirectUri(web.GetEndpoint("https"), "/signout-callback-oidc");
    web.WithIdentityClient(signIn, "Authentication:Shop");
}
```

| Client | Method | Credentials |
| --- | --- | --- |
| Web application, BFF | `AddAuthorizationCodeClient` | Like the production client: `WithGeneratedPrivateKeyJwt()` or `WithGeneratedClientSecret()` |
| SPA, native application | `AddAuthorizationCodeClient` | None. A SPA also needs `WithAllowedCorsOrigin(endpoint)` |
| Worker, job, API that calls another API | `AddClientCredentialsClient` | `WithGeneratedPrivateKeyJwt()` or `WithGeneratedClientSecret()`, required |
| No web application, but tests that need a user | `AddAuthorizationCodeClient` | None. `WithRedirectUri(new Uri("https://localhost/signin-tests"))`: nothing has to listen there |

`WithIdentityApiResource` and `WithIdentityClient` write the section and make the service wait for the provider. An authorization-code client needs `openid` and a redirect URI. A client-credentials client takes API scopes only. The generated keys and secrets are Aspire secret parameters: copy none of them to a file.

## 2. Read the section in each service

**API.** `RequireScope` accepts a token that has at least one of the scopes you give it.

```csharp
using Microsoft.AspNetCore.Authorization;

builder.Services.AddAuthentication("Bearer")
    .AddIdentityServerJwtBearer("Bearer", builder.Configuration.GetSection("Authentication:Inbound"));
builder.Services.AddAuthorizationBuilder()
    .AddPolicy("orders.read", policy => policy.RequireAuthenticatedUser().RequireScope("orders.read"));

app.UseAuthentication();
app.UseAuthorization();
app.MapGet("/orders", () => new[] { "order-001" }).RequireAuthorization("orders.read");
```

**Worker, or any service that calls the API in its own name.** The handler requests the token, caches it and renews it.

```csharp
using Aspire.IdentityServer.Client;

builder.Services
    .AddHttpClient<OrdersClient>(http => http.BaseAddress = new Uri("https://api"))
    .AddClientCredentialsHandler(
        builder.Configuration.GetSection("Orders:OAuth"),
        // Service discovery replaces https://api before this handler: allow the resolved address.
        options => options.AllowedOrigins.Add(
            new Uri(builder.Configuration["services:api:https:0"] ?? "https://api")));
```

`AllowedOrigins` holds the only addresses that receive the token. The key `services:api:https:0` comes from `worker.WithReference(api)`, where `api` is the resource name.

**Web application.** The paths are those that the AppHost registered.

```csharp
builder.Services.AddAuthentication(options =>
    {
        options.DefaultScheme = "cookie";
        options.DefaultChallengeScheme = "oidc";
    })
    .AddCookie("cookie", options => options.Cookie.Name = "shop-web")
    .AddIdentityServerOpenIdConnect(
        "oidc",
        builder.Configuration.GetSection("Authentication:Shop"),
        options =>
        {
            options.CallbackPath = "/signin-oidc";
            options.SignedOutCallbackPath = "/signout-callback-oidc";
            // Where a user who cancels the sign-in lands: a page that needs no account.
            options.AccessDeniedPath = "/";
        });
```

Before you write the sign-out, or a call to the API with the user's token, read [references/services.md](references/services.md): the access token expires long before the cookie.

## 3. Test with real tokens

The Testing package signs users in through the provider's own page, without a browser. Start one AppHost and share it between the tests.

```csharp
using System.Net.Http.Headers;
using Aspire.Hosting.Testing;

await app.ResourceNotifications.WaitForResourceHealthyAsync("idp");
await app.ResourceNotifications.WaitForResourceHealthyAsync("api");

// Every scope of the client: 200.
var alice = await app.GetUserTokensAsync("idp", "web", "alice");
// The machine client: 200.
var worker = await app.GetClientCredentialsTokensAsync("idp", "worker");
// Another scope of the same API: 403.
var writer = await app.GetUserTokensAsync("idp", "web", "alice", "openid orders.write");

using var http = app.CreateHttpClient("api", "https");
http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", alice.AccessToken);
```

A token without any scope of the API has another audience: the API answers 401, not 403. To test 403, the API needs a second scope.

These tests do not show that the worker itself gets its token. Check that the worker reads the orders, in its logs or by what it produces.

## 4. Production

The code of the services does not change. Outside run mode, the deployment fills the same sections with the values of the real provider, for example as environment variables (`Orders:OAuth:ClientId` becomes `Orders__OAuth__ClientId`).

| Section written by | Keys |
| --- | --- |
| `WithIdentityApiResource` | `Authority`, `Audience` |
| `WithIdentityClient` | `Authority`, `ClientId`, `Scopes` (separated by spaces), `AuthenticationMethod`: `none`, `client_secret_post` with `ClientSecret`, or `private_key_jwt` with `PrivateKeyPem` and `KeyId` |

`RequireScope` reads the `scope` claim, one string separated by spaces (RFC 9068). For a provider that names it otherwise, such as `scp` for Microsoft Entra ID, write the policy with `RequireAssertion`.

## When something fails

Correct the declaration or the certificate that the error points to. Keep the issuer, audience, signature, lifetime and HTTPS checks, and real tokens in the tests: without them, the tests no longer tell whether production works.

| Symptom | Cause and correction |
| --- | --- |
| `… is not one of the allowed origins of this … handler` | `AllowedOrigins` holds the logical name. Allow the resolved address, as in the worker above. |
| 401 from the API | The token has no scope of this API, or the section names another provider or audience. |
| 403 from the API | The token lacks the scope of the policy: add it to the client, or to the requested scopes. |
| `Configure …; the AppHost projects it` | The service reads another section than the one given to `WithIdentityApiResource` or `WithIdentityClient`. |
| `must use declared API scopes` | Declare the scope with `AddApiResource(…).WithScopes(…)` on the same provider. Case matters. |
| `requires authentication and API scopes only` | Give the machine client a key or a secret, and remove `openid`, `profile` and `offline_access`. |
| `needs an openid scope and a redirect URI` | Complete the authorization-code client. |
| `Client authentication is already configured` | Choose one credential method per client. |
| `Configuration key … is already assigned` | Give each client its own section. |
| The provider's error page after a redirect | `CallbackPath` differs from the path given to `WithRedirectUri`. |
| `cannot be deployed` during `aspire publish` | Move the provider and its projections inside `if (builder.ExecutionContext.IsRunMode)`. |
| `runs only in an AppHost started in Development or Testing` | Start the AppHost with its launch profile, or set `DOTNET_ENVIRONMENT=Development`. |
| `The bundled identity server is missing` | Build the AppHost. Its project must reference the Hosting package. |
| `reads configuration contract …, but the AppHost wrote …` | The packages have different versions: align them. |
| Untrusted certificate, `The SSL connection could not be established` | Ask the user to run `dotnet dev-certs https --trust`, which opens a system prompt, then start the AppHost again. |

## More

- [references/apphost.md](references/apphost.md): user claims, MFA, sign-up, refresh tokens, SPA, token exchange, existing keys, several providers.
- [references/services.md](references/services.md): sign-out, calls with the user's token or in the user's name, other OAuth libraries, custom section names.
- [references/testing.md](references/testing.md): the test helpers, a shared AppHost, MFA and sign-up in tests, CI.
- The API of the installed version, in XML: `~/.nuget/packages/thedotside.aspire.identityserver.hosting/<version>/lib/net10.0/`, and the same for `client`, `authentication` and `testing`.
- The complete guides, in French: https://github.com/thedotside/aspire-identityserver/tree/main/docs
