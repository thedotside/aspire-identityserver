using System.Security.Claims;
using Duende.IdentityServer.Models;
using Duende.IdentityServer.Services;
using Duende.IdentityServer.Validation;

namespace Aspire.IdentityServer.Server;

// Request-scoped: only a successful exchange can opt its own output out of the default subject claim.
internal sealed class TokenExchangeOutput
{
    public bool OmitSubject { get; set; }
}

internal sealed class TokenExchangeClaimsService(
    IProfileService profile,
    ILogger<DefaultClaimsService> logger,
    TokenExchangeOutput output
) : DefaultClaimsService(profile, logger)
{
    public override async Task<IReadOnlyCollection<Claim>> GetAccessTokenClaimsAsync(
        ClaimsPrincipal subject,
        ResourceValidationResult resourceResult,
        ValidatedRequest request,
        CancellationToken ct
    )
    {
        var claims = await base.GetAccessTokenClaimsAsync(subject, resourceResult, request, ct);
        // Keep sub on the internal principal for Duende's validation; remove only the JWT claim.
        if (
            output.OmitSubject
            && request
                is ValidatedTokenRequest { GrantType: TokenExchangeGrantValidator.GrantTypeValue }
        )
            return claims
                .Where(c => !string.Equals(c.Type, "sub", StringComparison.Ordinal))
                .ToArray();
        return claims;
    }
}
