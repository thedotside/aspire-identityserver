# More in the AppHost

`idp` is the result of `builder.AddIdentityServer("idp")`. No `using` is needed: the methods live in `Aspire.Hosting`. The AppHost checks the declarations when it starts, and stops with a message that names the client or the scope.

## User claims

```csharp
idp.AddTestUser("bob", "bob", "Bob Martin")
    .WithClaim("email", "bob@example.test")
    .WithClaim("given_name", "Bob")
    .WithClaim("team", "sales", "support");
idp.WithIdentityScope("teams", "team");
```

`AddTestUser` returns the user, `WithTestUser` returns the provider. A claim reaches the tokens when the client registers and requests a scope that carries it: `profile`, `email`, or a scope declared with `WithIdentityScope`. It then appears in the ID token, in UserInfo and in the access token of the sign-in. Several values make a JSON array, a single value makes a string. The subject is `idp:bob`, unless you give a `subjectId`.

## Several providers

Call `AddIdentityServer` once per provider. Each one has its own issuer, users, APIs and clients, so the same username or client ID can exist in both. Give each projection its own section, and each authentication scheme of a service its own name, cookie and callback paths.

## Lifetimes and refresh tokens

```csharp
signIn.WithScopes("offline_access")
    .WithRefreshTokenLifetime(TimeSpan.FromHours(8))
    .WithAccessTokenLifetime(TimeSpan.FromMinutes(1));
```

Access tokens last five minutes by default, for every client. Only an authorization-code client receives refresh tokens, when it registers and requests `offline_access`.

## SPA and tools outside the AppHost

```csharp
idp.AddAuthorizationCodeClient("spa")
    .WithScopes("openid", "profile", "orders.read")
    .WithRedirectUri(frontend.GetEndpoint("http"), "/callback")
    .WithAllowedCorsOrigin(frontend.GetEndpoint("http"));

idp.AddAuthorizationCodeClient("bruno")
    .WithScopes("openid", "orders.read")
    .WithRedirectUri(new Uri("http://127.0.0.1:8080/callback"));
```

These clients are public: no credentials, PKCE required. A SPA cannot read the environment of a server: serve it the authority, the client ID and the scopes, never a key. The API that it calls configures its own CORS.

## Second factor and sign-up

```csharp
idp.WithSimulatedMfa("111111", "urn:example:loa:mfa");
idp.WithSignUp("email", "given_name", "family_name");
```

Each is declared once per provider. A client that requests the level in `acr_values` is asked for the code; its tokens then carry `acr`, and `amr` with `mfa`. A client that sends `prompt=create` opens the sign-up page, which asks for a username, a password and these claims. The accounts created there disappear when the provider restarts.

## Token exchange

A machine client exchanges the access token of a signed-in user for a token of another API, in the name of the user (RFC 8693):

```csharp
var billing = idp.AddApiResource("billing-api").WithScopes("billing.read");
var delegated = idp.AddClientCredentialsClient("web-billing")
    .WithGeneratedPrivateKeyJwt()
    .WithScopes("billing.read")
    .WithTokenExchangeFrom(signIn, billing, TokenExchangeScopes.FromMachineClient, "email");
web.WithIdentityClient(delegated, "Billing:OAuth");
```

- `FromMachineClient`: the user's token proves who signed in, and the machine client requests the scopes.
- `FromSubjectToken`, the default: the user's token already targets this API and carries the requested scopes; the exchange only narrows them.
- The last arguments are the user claims to copy. `sub` is always kept.

The service side is in [services.md](services.md#call-an-api-in-the-name-of-the-user).

## Existing keys and secrets

Take them from an Aspire secret parameter, whose value comes from the user secrets of the AppHost:

```csharp
var secret = builder.AddParameter("orders-client-secret", secret: true);
idp.AddClientCredentialsClient("nightly-export")
    .WithClientSecret(secret)
    .WithScopes("orders.read");
```

`WithPrivateKeyJwt` and `WithBase64PrivateKeyJwt` take a private key in the same way, with its public JWK.

## Logout notifications

`WithBackChannelLogoutUri(web.GetEndpoint("https"), "/backchannel-logout")` posts a signed logout token when the session of the user ends; the application validates it. `WithFrontChannelLogoutUri` loads an address of the application in the sign-out page.

## Publish the AppHost

Outside run mode, give the services the values of the real provider under the same keys:

```csharp
if (!builder.ExecutionContext.IsRunMode)
{
    var authority = builder.AddParameter("identity-authority");
    var workerSecret = builder.AddParameter("worker-client-secret", secret: true);
    api.WithEnvironment("Authentication__Inbound__Authority", authority)
        .WithEnvironment("Authentication__Inbound__Audience", "orders-api");
    worker.WithEnvironment("Orders__OAuth__Authority", authority)
        .WithEnvironment("Orders__OAuth__ClientId", "worker")
        .WithEnvironment("Orders__OAuth__Scopes", "orders.read")
        .WithEnvironment("Orders__OAuth__AuthenticationMethod", "client_secret_post")
        .WithEnvironment("Orders__OAuth__ClientSecret", workerSecret);
}
```

## Dashboard

The provider has two commands in the Aspire dashboard: **Show registrations** lists its clients, APIs, scopes and users, and **Request a client token** requests a token for a machine client and shows its claims.
