param([string]$Version, [switch]$FromNuGet, [ValidateSet('net10.0', 'net11.0')][string]$TargetFramework, [switch]$KeepConsumers)
$ErrorActionPreference = 'Stop'
if (!$TargetFramework) {
    foreach ($framework in @('net10.0', 'net11.0')) {
        & $PSCommandPath -Version $Version -FromNuGet:$FromNuGet -TargetFramework $framework -KeepConsumers:$KeepConsumers
    }
    return
}
$repo = Split-Path $PSScriptRoot -Parent
# Versions come from the repository files, never from copies in this script.
if (!$Version) { $Version = ([xml](Get-Content (Join-Path $repo 'Directory.Build.props') -Raw)).Project.PropertyGroup.Version }
# Consumers are built with the Aspire floor of the published Hosting package.
$central = ([xml](Get-Content (Join-Path $repo 'Directory.Packages.props') -Raw)).Project.ItemGroup.PackageVersion
$aspire = ($central | Where-Object Include -eq 'Aspire.Hosting').Version
# The test consumer brings packages newer than its shared framework: from 1.21.0 on, OpenTelemetry
# needs System.Diagnostics.DiagnosticSource 11 on net10.0 too. The provider must load that copy.
$openTelemetry = (@('1.21.0', ($central | Where-Object Include -eq 'OpenTelemetry.Extensions.Hosting').Version) |
    Sort-Object { [version]$_ })[-1]
$feed = Join-Path $repo 'artifacts/packages'
if (!$FromNuGet -and !(Test-Path (Join-Path $feed "TheDotSide.Aspire.IdentityServer.Hosting.$Version.nupkg"))) {
    throw 'Build the packages with eng/pack.ps1 first.'
}
# Use a unique directory and NuGet cache so a prior build cannot mask a broken package.
$consumer = Join-Path ([System.IO.Path]::GetTempPath()) ("aspire-identityserver-smoke-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $consumer | Out-Null
$sdkMajor = $TargetFramework.Substring(3).Split('.')[0]
# Build consumers with their own SDK family too, without inheriting this repository's SDK 11 pin.
@{ sdk = @{ version = "$sdkMajor.0.100"; rollForward = 'latestFeature'; allowPrerelease = $false } } |
    ConvertTo-Json -Depth 3 | Set-Content (Join-Path $consumer 'global.json')
$escapedFeed = [System.Security.SecurityElement]::Escape($feed)
$localSource = if ($FromNuGet) { '' } else { "<add key=`"local`" value=`"$escapedFeed`"/>" }
@"
<configuration><packageSources><clear/>$localSource<add key="nuget" value="https://api.nuget.org/v3/index.json"/></packageSources></configuration>
"@ | Set-Content (Join-Path $consumer 'NuGet.Config')
'<Project />' | Set-Content (Join-Path $consumer 'Directory.Build.props')
'<Project />' | Set-Content (Join-Path $consumer 'Directory.Build.targets')
'<Project><PropertyGroup><ManagePackageVersionsCentrally>false</ManagePackageVersionsCentrally></PropertyGroup></Project>' |
    Set-Content (Join-Path $consumer 'Directory.Packages.props')
@"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><TargetFramework>$TargetFramework</TargetFramework><OutputType>Exe</OutputType><ImplicitUsings>enable</ImplicitUsings><Nullable>enable</Nullable><IsAspireHost>true</IsAspireHost><AspireUseCliBundle>true</AspireUseCliBundle></PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Aspire.Hosting.AppHost" Version="$aspire" />
    <PackageReference Include="TheDotSide.Aspire.IdentityServer.Hosting" Version="$Version" />
    <PackageReference Include="TheDotSide.Aspire.IdentityServer.Client" Version="$Version" />
  </ItemGroup>
</Project>
"@ | Set-Content (Join-Path $consumer 'Consumer.csproj')
@'
using System.Net.Http.Json;
using System.Text.Json;
using Aspire.IdentityServer.Client;
var builder = DistributedApplication.CreateBuilder(new DistributedApplicationOptions { Args = args, DisableDashboard = true });
var idp = builder.AddIdentityServer("package-idp");
idp.AddApiResource("package-api").WithScopes("read");
var generated = idp.AddClientCredentialsClient("package-generated").WithGeneratedBase64PrivateKeyJwt().WithScopes("read");
var importedValue = (await generated.PrivateKeyBase64!.Resource.GetValueAsync(default))!;
var imported = idp.AddClientCredentialsClient("package-imported").WithBase64PrivateKeyJwt(importedValue).WithScopes("read");
var parameter = builder.AddParameter("package-private-jwk", () => importedValue, secret: true);
var deferred = idp.AddClientCredentialsClient("package-parameter").WithBase64PrivateKeyJwt(parameter, generated.PublicJwk!).WithScopes("read");
var pem = idp.AddClientCredentialsClient("package-pem").WithGeneratedPrivateKeyJwt().WithScopes("read");
// For the test consumer: a user signs in through a public client, whose callback is never called.
idp.WithTestUser("package-user", "package-password");
idp.AddAuthorizationCodeClient("package-browser").WithScopes("openid", "read").WithRedirectUri(idp.GetEndpoint("https"), "/signin-package");

// Aspire Testing invokes this entry point too. Let it control the AppHost lifetime.
if (!args.Contains("--package-smoke=true", StringComparer.Ordinal))
{
    await builder.Build().RunAsync();
    return;
}

await using var app = builder.Build();
using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(2));
await app.StartAsync(timeout.Token);
try
{
    await app.ResourceNotifications.WaitForResourceHealthyAsync("package-idp", timeout.Token);
    using var http = new HttpClient();
    var metadata = await http.GetFromJsonAsync<JsonElement>($"{generated.Authority.Url}/.well-known/openid-configuration", timeout.Token);
    var endpoint = metadata.GetProperty("token_endpoint").GetString()!;
    var issuer = metadata.GetProperty("issuer").GetString()!;
    foreach (var client in new[] { generated, imported, deferred, pem })
    {
        var options = new IdentityClientOptions
        {
            ClientId = client.ClientId, KeyId = client.KeyId,
            PrivateKeyBase64 = client.PrivateKeyBase64 is { } base64 ? await base64.Resource.GetValueAsync(timeout.Token) : null,
            PrivateKeyPem = client.PrivateKeyPem is { } key ? await key.Resource.GetValueAsync(timeout.Token) : null
        };
        using var response = await http.PostAsync(endpoint, new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["grant_type"] = "client_credentials", ["scope"] = "read", ["client_id"] = client.ClientId,
            ["client_assertion_type"] = PrivateKeyJwt.AssertionType, ["client_assertion"] = PrivateKeyJwt.CreateAssertion(options, issuer)
        }), timeout.Token);
        response.EnsureSuccessStatusCode();
        var token = await response.Content.ReadFromJsonAsync<JsonElement>(timeout.Token);
        if (string.IsNullOrWhiteSpace(token.GetProperty("access_token").GetString())) throw new Exception("Missing access token.");
    }
    Console.WriteLine("PACKAGE_SMOKE_OK: packaged provider authenticated generated, imported and deferred Base64 JWK clients plus legacy PEM.");
}
finally { await app.StopAsync(CancellationToken.None); }
'@ | Set-Content (Join-Path $consumer 'Program.cs')
Push-Location $consumer
try {
    dotnet restore --packages (Join-Path $consumer 'packages')
    if ($LASTEXITCODE -ne 0) { throw 'Package consumer restore failed.' }
    $assets = Get-Content (Join-Path $consumer 'obj/project.assets.json') -Raw | ConvertFrom-Json
    $restoredLibraries = $assets.libraries.PSObject.Properties.Name
    foreach ($name in @('TheDotSide.Aspire.IdentityServer.Hosting', 'TheDotSide.Aspire.IdentityServer.Runtime', 'TheDotSide.Aspire.IdentityServer.Client')) {
        if ($restoredLibraries -notcontains "$name/$Version") { throw "The renamed package $name was not restored." }
        $assembly = if ($name.EndsWith('.Runtime')) { 'Aspire.IdentityServer.Server' } else { $name.Substring('TheDotSide.'.Length) }
        $runtimeAssets = $assets.targets.$TargetFramework."$name/$Version".runtime.PSObject.Properties.Name
        if ($runtimeAssets -notcontains "lib/$TargetFramework/$assembly.dll") { throw "NuGet did not select the $TargetFramework asset of $name." }
    }
    if ($restoredLibraries -match '^Aspire\.IdentityServer\.(Hosting|Runtime|Client)/') {
        throw 'The consumer still depends on an old IdentityServer package identifier.'
    }
    # A build server would keep a file of this folder open after the build.
    dotnet build --no-restore --disable-build-servers
    if ($LASTEXITCODE -ne 0) { throw 'Package consumer build failed.' }
    # The provider folder holds only the Runtime closure, with a deps.json of its own.
    $runtime = Join-Path $consumer "bin/Debug/$TargetFramework/identityserver"
    $runtimeConfig = Get-Content (Join-Path $runtime 'Aspire.IdentityServer.Server.runtimeconfig.json') -Raw | ConvertFrom-Json
    if ($runtimeConfig.runtimeOptions.tfm -ne $TargetFramework) { throw 'The provider runtime does not match the consumer framework.' }
    if ((Get-ChildItem -Path $runtime -Filter '*.deps.json' -Recurse).Name -ne 'Aspire.IdentityServer.Server.deps.json') { throw 'The provider folder must contain its own deps.json only.' }
    foreach ($foreign in @('Consumer.dll', 'Aspire.Hosting.dll', 'Aspire.IdentityServer.Client.dll')) {
        if (Test-Path (Join-Path $runtime $foreign)) { throw "The provider folder contains a consumer assembly: $foreign" }
    }
    if (!(Test-Path (Join-Path $runtime 'Duende.IdentityServer.dll'))) { throw 'The provider folder misses Duende.IdentityServer.dll.' }
    # A test project referencing the AppHost receives the provider folder and starts it through
    # DistributedApplicationTestingBuilder, as consumers' distributed tests do.
    # A sibling folder: inside the AppHost folder, its sources would join the AppHost's globs.
    $tests = "$consumer-tests"
    New-Item -ItemType Directory -Path $tests | Out-Null
    foreach ($file in @('global.json', 'NuGet.Config', 'Directory.Build.props', 'Directory.Build.targets', 'Directory.Packages.props')) {
        Copy-Item (Join-Path $consumer $file) (Join-Path $tests $file)
    }
@"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><TargetFramework>$TargetFramework</TargetFramework><OutputType>Exe</OutputType><ImplicitUsings>enable</ImplicitUsings><Nullable>enable</Nullable><IsTestProject>true</IsTestProject></PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Aspire.Hosting.Testing" Version="$aspire" />
    <PackageReference Include="TheDotSide.Aspire.IdentityServer.Testing" Version="$Version" />
    <PackageReference Include="TheDotSide.Aspire.IdentityServer.Authentication" Version="$Version" />
    <PackageReference Include="OpenTelemetry.Extensions.Hosting" Version="$openTelemetry" />
    <ProjectReference Include="$consumer/Consumer.csproj" />
  </ItemGroup>
</Project>
"@ | Set-Content (Join-Path $tests 'ConsumerTests.csproj')
@'
using Aspire.Hosting;
using Aspire.Hosting.Testing;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
await using var builder = await DistributedApplicationTestingBuilder.CreateAsync<Projects.Consumer>(["DcpPublisher:RandomizePorts=true"]);
await using var app = await builder.BuildAsync();
using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(2));
await app.StartAsync(timeout.Token);
await app.ResourceNotifications.WaitForResourceHealthyAsync("package-idp", timeout.Token);
using var http = app.CreateHttpClient("package-idp", "https");
using var discovery = await http.GetAsync("/.well-known/openid-configuration", timeout.Token);
discovery.EnsureSuccessStatusCode();
var machine = await app.GetClientCredentialsTokensAsync("package-idp", "package-generated", cancellationToken: timeout.Token);
var user = await app.GetUserTokensAsync("package-idp", "package-browser", "package-user", cancellationToken: timeout.Token);
if (machine.Scope != "read" || string.IsNullOrWhiteSpace(user.AccessToken) || string.IsNullOrWhiteSpace(user.IdToken)) throw new Exception("The Testing package did not obtain the expected tokens.");
// An API built with the Authentication package validates both tokens against the packaged provider.
var authority = (await app.GetIdentityClientOptionsAsync("package-idp", "package-generated", timeout.Token)).Authority;
var settings = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?> { ["Inbound:Authority"] = authority, ["Inbound:Audience"] = "package-api" }).Build();
var services = new ServiceCollection().AddLogging();
services.AddAuthentication().AddIdentityServerJwtBearer("api", settings.GetSection("Inbound"));
await using var provider = services.BuildServiceProvider();
var bearer = provider.GetRequiredService<IOptionsMonitor<JwtBearerOptions>>().Get("api");
var metadata = await bearer.ConfigurationManager!.GetConfigurationAsync(timeout.Token);
var validation = bearer.TokenValidationParameters.Clone();
validation.ValidIssuer = metadata.Issuer;
validation.ValidAudience = bearer.Audience;
validation.IssuerSigningKeys = metadata.SigningKeys;
foreach (var token in new[] { machine.AccessToken, user.AccessToken })
{
    var result = await new JsonWebTokenHandler().ValidateTokenAsync(token, validation);
    if (!result.IsValid) throw new Exception("The Authentication package refused a token of the provider.", result.Exception);
}
Console.WriteLine("PACKAGE_TEST_CONSUMER_OK: a test project started the packaged provider through DistributedApplicationTestingBuilder, obtained client and user tokens with the Testing package and validated them with the Authentication package.");
'@ | Set-Content (Join-Path $tests 'Program.cs')
    # The AppHost is already built: rebuilding it from this restore loses its reference assembly.
    dotnet build (Join-Path $tests 'ConsumerTests.csproj') --packages (Join-Path $consumer 'packages') -p:BuildProjectReferences=false --disable-build-servers
    if ($LASTEXITCODE -ne 0) { throw 'Test consumer build failed.' }
    if (!(Test-Path (Join-Path $tests "bin/Debug/$TargetFramework/identityserver/Aspire.IdentityServer.Server.dll"))) {
        throw 'The test project did not receive the provider folder.'
    }
    # Without an assembly newer than the framework's, this consumer would prove nothing on net10.0.
    if ($TargetFramework -eq 'net10.0') {
        $newer = Join-Path $tests "bin/Debug/$TargetFramework/identityserver/System.Diagnostics.DiagnosticSource.dll"
        if (!(Test-Path $newer) -or [System.Reflection.AssemblyName]::GetAssemblyName($newer).Version.Major -le 10) {
            throw 'The test project no longer restores an assembly newer than the .NET 10 framework: choose another package.'
        }
    }
    # Direct execution keeps the finite smoke check independent of the interactive Aspire CLI.
    # Without a launch profile, the AppHost environment must be set explicitly.
    $consumerAssembly = Join-Path $consumer "bin/Debug/$TargetFramework/Consumer.dll"
    $previousEnvironment = $env:DOTNET_ENVIRONMENT
    try {
        $env:DOTNET_ENVIRONMENT = 'Production'
        $refusedOutput = & dotnet $consumerAssembly '--package-smoke=true' 2>&1
        if ($LASTEXITCODE -eq 0 -or !($refusedOutput -match 'runs only in an AppHost started in Development or Testing')) {
            $refusedOutput | Write-Output
            throw 'The packaged provider accepted a Production AppHost.'
        }
        $env:DOTNET_ENVIRONMENT = 'Development'
        $runOutput = & dotnet $consumerAssembly '--package-smoke=true' 2>&1
        $runResult = $LASTEXITCODE
    } finally { $env:DOTNET_ENVIRONMENT = $previousEnvironment }
    $runOutput | Write-Output
    if ($runResult -ne 0 -or !($runOutput -match 'PACKAGE_SMOKE_OK:')) { throw 'Package consumer failed.' }

    try {
        $env:DOTNET_ENVIRONMENT = 'Development'
        $testOutput = & dotnet (Join-Path $tests "bin/Debug/$TargetFramework/ConsumerTests.dll") 2>&1
        $testResult = $LASTEXITCODE
    } finally { $env:DOTNET_ENVIRONMENT = $previousEnvironment }
    $testOutput | Write-Output
    if ($testResult -ne 0 -or !($testOutput -match 'PACKAGE_TEST_CONSUMER_OK:')) { throw 'Test consumer failed.' }
    Write-Host "Verified independent consumers ($TargetFramework)."
} finally {
    Pop-Location
    # Each run restores its own copy of every package, about 700 MB: remove it after a failure too.
    # Aspire's orchestrator leaves the folder a second or two after the AppHost, and Windows
    # refuses to remove a folder in use: try again for a few seconds.
    foreach ($folder in @($consumer, "$consumer-tests") | Where-Object { Test-Path $_ }) {
        for ($attempt = 0; !$KeepConsumers -and $attempt -lt 10 -and (Test-Path $folder); $attempt++) {
            if ($attempt) { Start-Sleep -Seconds 1 }
            Remove-Item $folder -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path $folder) { Write-Host "Not removed: $folder" }
    }
}
