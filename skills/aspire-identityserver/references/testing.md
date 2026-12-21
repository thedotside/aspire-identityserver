# More on tests

The helpers extend a started `DistributedApplication`, in the namespace `Aspire.Hosting.Testing`. They use the real endpoints of the provider: authorization code with PKCE, its sign-in form, then the token endpoint with the credentials of the client. The web application of the client does not have to run.

| Method | Result |
| --- | --- |
| `GetUserTokensAsync(provider, clientId, username, scope?, acrValues?)` | Tokens of a user declared in the AppHost. |
| `GetClientCredentialsTokensAsync(provider, clientId, scope?)` | Token of a machine client. |
| `GetSignUpTokensAsync(provider, clientId, username, password, claims?, scope?, acrValues?)` | Creates an account through the sign-up page, then returns its tokens. |
| `GetIdentityClientOptionsAsync(provider, clientId)` | The settings of a client, credentials included, as its service receives them. |

- `IdentityTokens` holds `AccessToken`, `IdToken`, `RefreshToken` (with `offline_access`), `Scope`, `TokenType` and `ExpiresIn`.
- Without `scope`, the request asks for every scope of the client.
- A wrong name, or a client of the other type, throws `ArgumentException`. A refused token request throws `TokenEndpointException`, whose `Error` holds the OAuth code; the packages before 11.6.1 throw a plain `HttpRequestException` here.

## One AppHost for all the tests

Starting an AppHost takes several seconds. With TUnit:

```csharp
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Testing;
using TUnit.Core.Interfaces;

public sealed class ShopApp : IAsyncInitializer, IAsyncDisposable
{
    private IDistributedApplicationTestingBuilder? builder;
    public DistributedApplication App { get; private set; } = null!;

    public async Task InitializeAsync()
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(3));
        builder = await DistributedApplicationTestingBuilder
            .CreateAsync<Projects.Shop_AppHost>(timeout.Token);
        App = await builder.BuildAsync(timeout.Token);
        await App.StartAsync(timeout.Token);
        await App.ResourceNotifications.WaitForResourceHealthyAsync("idp", timeout.Token);
        await App.ResourceNotifications.WaitForResourceHealthyAsync("api", timeout.Token);
    }

    public async ValueTask DisposeAsync()
    {
        if (App is not null) await App.DisposeAsync();
        if (builder is not null) await builder.DisposeAsync();
    }
}

[ClassDataSource<ShopApp>(Shared = SharedType.PerTestSession)]
public sealed class OrdersTests(ShopApp shop);
```

xUnit does the same with a collection fixture, NUnit with a `SetUpFixture`.

## A worker

A worker has no endpoint to call: read its logs until the line that proves the work. Pass the resource itself: with a string, `WatchAsync` expects the name of the running instance, which has a suffix, and waits for nothing.

```csharp
using Aspire.Hosting.ApplicationModel;
using Microsoft.Extensions.DependencyInjection;

using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(60));
var model = shop.App.Services.GetRequiredService<DistributedApplicationModel>();
var worker = model.Resources.Single(resource => resource.Name == "worker");
var logs = shop.App.Services.GetRequiredService<ResourceLoggerService>();
await foreach (var batch in logs.WatchAsync(worker).WithCancellation(timeout.Token))
    if (batch.Any(line => line.Content.Contains("Received 2 orders", StringComparison.Ordinal)))
        return;
```

## MFA and sign-up

```csharp
var strong = await app.GetUserTokensAsync("idp", "web", "alice", acrValues: "urn:example:loa:mfa");

var ada = await app.GetSignUpTokensAsync(
    "idp", "web", $"ada-{Guid.NewGuid():N}", "Passw0rd!",
    new Dictionary<string, string>
    {
        ["email"] = "ada@example.test",
        ["given_name"] = "Ada",
        ["family_name"] = "Lovelace",
    });
```

The helper types the MFA code itself. The keys of the dictionary are exactly the claims of `WithSignUp`. An account lives as long as the shared AppHost: give each test its own username.

## Continuous integration

Docker and a browser are not needed. The development certificate must be trusted, because the services check it. On an Ubuntu runner:

```bash
dotnet dev-certs https --export-path "$RUNNER_TEMP/aspire-https.crt" --format PEM
sudo cp "$RUNNER_TEMP/aspire-https.crt" /usr/local/share/ca-certificates/
sudo update-ca-certificates
```

Journeys that depend on the browser, such as the cookies of the application or its sign-out, still need Playwright.
