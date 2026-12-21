# More in the services

## Sign-in, sign-up and sign-out of a web application

```csharp
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.OpenIdConnect;

builder.Services.AddAntiforgery();

app.MapGet("/signin", () => Results.Challenge(
    new AuthenticationProperties { RedirectUri = "/" }, ["oidc"]));

// Needs WithSignUp on the provider.
app.MapGet("/signup", () => Results.Challenge(
    new OpenIdConnectChallengeProperties { RedirectUri = "/", Prompt = "create" }, ["oidc"]));

app.MapPost("/signout", async (HttpContext context, IAntiforgery antiforgery) =>
{
    await antiforgery.ValidateRequestAsync(context);
    await context.SignOutAsync("oidc", new AuthenticationProperties { RedirectUri = "/" });
    await context.SignOutAsync("cookie");
});
```

The page that shows the sign-out button puts the token of `antiforgery.GetAndStoreTokens(context)` in its form. Sign out with a POST: a plain link would let another site end the session.

To request a level of [simulated MFA](apphost.md#second-factor-and-sign-up), in the options of `AddIdentityServerOpenIdConnect`:

```csharp
options.AdditionalAuthorizationParameters["acr_values"] = "urn:example:loa:mfa";
// The ASP.NET Core handler drops acr from the signed-in user by default.
options.ClaimActions.Remove("acr");
```

## Call an API with the user's token

When the client requested a scope of the API, the access token of the sign-in already targets it. The helper saves the tokens in the cookie, and the cookie outlives the access token, which lasts five minutes by default. When the token has expired, sign the user in again. No page appears while the session of the provider lasts:

```csharp
using System.Globalization;
using System.Net.Http.Headers;
using Microsoft.AspNetCore.Authentication;

app.MapGet("/my-orders", async (HttpContext context, IHttpClientFactory clients) =>
{
    var expiry = await context.GetTokenAsync("expires_at");
    if (DateTimeOffset.Parse(expiry!, CultureInfo.InvariantCulture) <= DateTimeOffset.UtcNow)
        return Results.Challenge(
            new AuthenticationProperties { RedirectUri = "/my-orders" }, ["oidc"]);

    using var request = new HttpRequestMessage(HttpMethod.Get, "https://api/orders");
    request.Headers.Authorization = new AuthenticationHeaderValue(
        "Bearer", await context.GetTokenAsync("access_token"));
    using var response = await clients.CreateClient().SendAsync(request, context.RequestAborted);
    return Results.Content(
        await response.Content.ReadAsStringAsync(context.RequestAborted),
        "application/json",
        statusCode: (int)response.StatusCode);
}).RequireAuthorization();
```

Test the expiry, not the 401: a 401 with another cause, such as a missing scope, would start sign-ins without end. A call that cannot follow a redirect, such as a `fetch` in a page, needs a [refresh token](apphost.md#lifetimes-and-refresh-tokens) instead.

## Call an API in the name of the user

When the API is another audience, exchange the token. The AppHost side is in [apphost.md](apphost.md#token-exchange).

```csharp
using Aspire.IdentityServer.Client;
using Microsoft.AspNetCore.Authentication;

builder.Services.AddHttpContextAccessor();
builder.Services
    .AddHttpClient("billing", http => http.BaseAddress = new Uri("https://billing"))
    .AddTokenExchangeHandler(builder.Configuration.GetSection("Billing:OAuth"), options =>
    {
        options.AllowedOrigins.Add(
            new Uri(builder.Configuration["services:billing:https:0"] ?? "https://billing"));
        options.SubjectTokenProvider = async (services, request, cancellationToken) =>
        {
            var context = services.GetRequiredService<IHttpContextAccessor>().HttpContext;
            return context is null ? null : await context.GetTokenAsync("access_token");
        };
    });
```

The handler exchanges the token at each request and stores nothing. The provider refuses an expired user token with `invalid_grant`: check the expiry first, as above. The package comes with `Authentication`, or alone as `TheDotSide.Aspire.IdentityServer.Client`.

## Errors of the token endpoint

Both handlers throw `TokenEndpointException`, an `HttpRequestException` whose `Error` holds the OAuth code, such as `invalid_client` or `invalid_scope`. No answer in time: `TimeoutException`, which is not an `HttpRequestException`. A background loop that must survive an unavailable provider catches both.

## An API that accepts two providers

Register one scheme per provider, each with its own section, and name the scheme in each policy with `AddAuthenticationSchemes`.

## Another OAuth library

The section is ordinary configuration. `IdentityClientOptions`, in the Client package, binds it:

```csharp
using Aspire.IdentityServer.Client;

var client = builder.Configuration.GetSection("Orders:OAuth").Get<IdentityClientOptions>()!;
// issuer: the "issuer" value of the discovery document.
var assertion = PrivateKeyJwt.CreateAssertion(client, issuer);
```

- An assertion serves once: create one for each token request, retries included.
- `ClientCredentials.CreateRequest` and `TokenExchange.CreateRequest` build the whole request.
- There is no adapter for Duende BFF: give it these values, and the assertion at its extension points.

## Names that a component already expects

In the AppHost, map each field to its key instead of naming a section. Only the fields that you map are written:

```csharp
worker.WithIdentityClient(ordersReader, keys => keys
    .Authority("Partner:Issuer")
    .ClientId("Partner:ClientId")
    .PrivateKeyPem("Partner:SigningKey")
    .KeyId("Partner:KeyId")
    .Scopes("Partner:Scopes"));
```

## Without the Authentication package

`AddJwtBearer` takes `Authority` and `Audience` from the section. Set `MapInboundClaims = false`. The `scope` claim is one string separated by spaces: split it, because `RequireClaim("scope", "orders.read")` only matches a token with that single scope.
