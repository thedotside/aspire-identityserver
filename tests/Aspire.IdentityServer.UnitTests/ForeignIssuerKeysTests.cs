using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using Aspire.IdentityServer.Server;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Aspire.IdentityServer.Tests;

/// <summary>The tokens of another provider that an exchange accepts, against in-memory metadata: no network.</summary>
public sealed class ForeignIssuerKeysTests
{
    private const string Issuer = "https://idp-b.test";

    [Test]
    public async Task A_token_of_the_trusted_provider_is_accepted()
    {
        using var provider = new FakeIssuer();
        var keys = new ForeignIssuerKeys(provider, new ManualTime());
        var token = await keys.ValidateAsync(provider.Token(), Issuer, default);
        await Assert.That(token?.Subject).IsEqualTo("alice");
    }

    [Test]
    [Arguments("issuer")]
    [Arguments("algorithm")]
    [Arguments("unsigned")]
    [Arguments("type")]
    [Arguments("expired")]
    [Arguments("no-expiration")]
    public async Task A_published_key_is_not_enough_to_accept_a_token(string change)
    {
        // The provider signs each token with the key that it publishes: only the change is wrong.
        using var provider = new FakeIssuer();
        var keys = new ForeignIssuerKeys(provider, new ManualTime());
        await Assert
            .That(await keys.ValidateAsync(provider.Token(change), Issuer, default))
            .IsNull();
    }

    [Test]
    public async Task A_rotated_key_is_accepted_after_a_refresh_and_the_former_one_refused()
    {
        var time = new ManualTime();
        using var provider = new FakeIssuer();
        var keys = new ForeignIssuerKeys(provider, time);
        var former = provider.Token();
        await Assert.That(await keys.ValidateAsync(former, Issuer, default)).IsNotNull();
        provider.RotateKey();
        var renewed = provider.Token();
        // An unknown key asks the trusted provider for its keys once per interval, not per token.
        await Assert.That(await keys.ValidateAsync(renewed, Issuer, default)).IsNull();
        await Assert.That(provider.KeyRequests).IsEqualTo(1);
        time.Advance(ForeignIssuerKeys.MinimumRefreshInterval);
        await Assert.That(await keys.ValidateAsync(renewed, Issuer, default)).IsNotNull();
        await Assert.That(await keys.ValidateAsync(former, Issuer, default)).IsNull();
        await Assert.That(provider.KeyRequests).IsEqualTo(2);
    }

    [Test]
    [Arguments("https://idp-c.test", Issuer + "/jwks")]
    [Arguments(Issuer, "https://idp-c.test/jwks")]
    public async Task Metadata_that_lead_to_another_provider_give_no_key(
        string issuer,
        string jwksUri
    )
    {
        using var provider = new FakeIssuer { DeclaredIssuer = issuer, JwksUri = jwksUri };
        var keys = new ForeignIssuerKeys(provider, new ManualTime());
        await Assert
            .That(() => keys.ValidateAsync(provider.Token(), Issuer, default))
            .Throws<SecurityTokenException>();
        await Assert.That(provider.KeyRequests).IsEqualTo(0);
    }

    /// <summary>The discovery document and the keys of a provider that signs its own tokens.</summary>
    private sealed class FakeIssuer : HttpMessageHandler, IHttpClientFactory
    {
        private RSA key = RSA.Create(2048);
        private string keyId = "key-1";
        public string DeclaredIssuer { get; init; } = Issuer;
        public string JwksUri { get; init; } = Issuer + "/jwks";
        public int KeyRequests { get; private set; }

        public HttpClient CreateClient(string name) => new(this, disposeHandler: false);

        public void RotateKey()
        {
            key.Dispose();
            key = RSA.Create(2048);
            keyId = "key-2";
        }

        public string Token(string change = "") =>
            new JsonWebTokenHandler { SetDefaultTimesOnTokenCreation = false }.CreateToken(
                new SecurityTokenDescriptor
                {
                    Issuer = change is "issuer" ? "https://idp-c.test" : Issuer,
                    TokenType = change is "type" ? "JWT" : "at+jwt",
                    Expires = change switch
                    {
                        "expired" => DateTime.UtcNow.AddMinutes(-1),
                        "no-expiration" => null,
                        _ => DateTime.UtcNow.AddMinutes(5),
                    },
                    Claims = new Dictionary<string, object>(StringComparer.Ordinal)
                    {
                        ["sub"] = "alice",
                    },
                    SigningCredentials = change is "unsigned"
                        ? null
                        : new SigningCredentials(
                            new RsaSecurityKey(key) { KeyId = keyId },
                            change is "algorithm"
                                ? SecurityAlgorithms.RsaSha384
                                : SecurityAlgorithms.RsaSha256
                        ),
                }
            );

        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken
        )
        {
            if (
                request.RequestUri!.AbsolutePath.EndsWith(
                    "/openid-configuration",
                    StringComparison.Ordinal
                )
            )
                return Task.FromResult(
                    new HttpResponseMessage(HttpStatusCode.OK)
                    {
                        Content = JsonContent.Create(
                            new { issuer = DeclaredIssuer, jwks_uri = JwksUri }
                        ),
                    }
                );
            KeyRequests++;
            return Task.FromResult(
                new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(
                        $$"""{"keys":[{{TestKeys.Public(key, keyId)}}]}""",
                        Encoding.UTF8,
                        "application/json"
                    ),
                }
            );
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
                key.Dispose();
            base.Dispose(disposing);
        }
    }
}
