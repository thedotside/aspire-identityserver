using Duende.IdentityServer;
using Duende.IdentityServer.Configuration;
using Duende.IdentityServer.Models;
using Duende.IdentityServer.Services;

namespace Aspire.IdentityServer.Server;

// Request-scoped: only a successful exchange can opt its own output out of the default subject claim.
internal sealed class TokenExchangeOutput
{
    public bool OmitSubject { get; set; }
}

internal sealed class TokenExchangeTokenCreationService(
    TimeProvider timeProvider,
    IKeyMaterialService keys,
    IdentityServerOptions options,
    ILogger<DefaultTokenCreationService> logger,
    TokenExchangeOutput output
) : DefaultTokenCreationService(timeProvider, keys, options, logger)
{
    protected override Task<string> CreatePayloadAsync(Token token)
    {
        // Keep sub on the internal principal for Duende's validation; remove only the JWT claim.
        if (UsesCompatibilityType(token))
            token.Claims = token
                .Claims.Where(c => !string.Equals(c.Type, "sub", StringComparison.Ordinal))
                .ToArray();
        return base.CreatePayloadAsync(token);
    }

    protected override async Task<Dictionary<string, object>> CreateHeaderElementsAsync(Token token)
    {
        var headers = await base.CreateHeaderElementsAsync(token);
        if (UsesCompatibilityType(token))
            headers["typ"] = "aspire-token-exchange+jwt";
        return headers;
    }

    private bool UsesCompatibilityType(Token token) =>
        output.OmitSubject
        && string.Equals(
            token.Type,
            IdentityServerConstants.TokenTypes.AccessToken,
            StringComparison.Ordinal
        );
}
