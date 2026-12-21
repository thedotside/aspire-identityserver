# Checks that the versions the documentation states match the repository files, and that packages
# are compared with the last published version. Tool versions that Renovate bumps are not cited in
# the guides; these ones change deliberately.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$properties = ([xml](Get-Content (Join-Path $repo 'Directory.Build.props') -Raw)).Project.PropertyGroup
$version = $properties.Version
$aspire = (([xml](Get-Content (Join-Path $repo 'Directory.Packages.props') -Raw)).Project.ItemGroup.PackageVersion |
    Where-Object Include -eq 'Aspire.Hosting').Version
$contract = [regex]::Match((Get-Content (Join-Path $repo 'src/Shared/RuntimeContract.cs') -Raw), 'int Version = (\d+);').Groups[1].Value
$expectations = @(
    @{ File = 'README.md'; Text = "Version: ``$version``" }
    @{ File = 'README.md'; Text = "Aspire $aspire or later" }
    @{ File = 'docs/README.md'; Text = "version ``$version``, sur .NET 10 et .NET 11 et Aspire $aspire ou ultérieur" }
    @{ File = 'docs/demarrage.md'; Text = "Aspire ``$aspire`` ou ultérieur" }
    @{ File = 'docs/demarrage.md'; Text = "<PackageReference Include=`"Aspire.Hosting.AppHost`" Version=`"$aspire`" />" }
    @{ File = 'docs/demarrage.md'; Text = "Include=`"TheDotSide.Aspire.IdentityServer.Hosting`" Version=`"$version`"" }
    @{ File = 'docs/tests.md'; Text = "<PackageReference Include=`"Aspire.Hosting.Testing`" Version=`"$aspire`" />" }
    @{ File = 'docs/tests.md'; Text = "Include=`"TheDotSide.Aspire.IdentityServer.Testing`" Version=`"$version`"" }
    @{ File = 'docs/reference.md'; Text = "``IdentityServer__ContractVersion``, version ``$contract``" }
    @{ File = 'docs/compatibilite-dotnet.md'; Text = "| Contrat Hosting/Runtime | $contract | $contract |" }
)
$failures = @(foreach ($expectation in $expectations) {
    $content = Get-Content (Join-Path $repo $expectation.File) -Raw
    if (!$content.Contains($expectation.Text)) { "$($expectation.File) must state: $($expectation.Text)" }
})
# The changelog lists the versions from the newest: the first dated one before this one is published.
$published = [regex]::Matches((Get-Content (Join-Path $repo 'CHANGELOG.md') -Raw), '(?m)^## (\d+\.\d+\.\d+) - \d{4}-') |
    ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne $version } | Select-Object -First 1
if ($properties.PackageValidationBaselineVersion -ne $published) {
    $failures += "Directory.Build.props must state the last published version: <PackageValidationBaselineVersion>$published</PackageValidationBaselineVersion>"
}
# The packages embed the README, and nuget.org drops its relative links.
$failures += [regex]::Matches((Get-Content (Join-Path $repo 'README.md') -Raw), '\]\((?!https://|#)[^)]*\)') |
    ForEach-Object { "README.md needs an absolute https link instead of: $($_.Value)" }
if ($failures) { $failures | ForEach-Object { Write-Error $_ -ErrorAction Continue }; exit 1 }
Write-Host "Documented versions match: package $version after $published, Aspire floor $aspire, contract $contract."
