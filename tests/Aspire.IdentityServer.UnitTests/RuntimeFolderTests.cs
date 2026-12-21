using System.Diagnostics;
using System.Reflection;
using System.Text.Json;

namespace Aspire.IdentityServer.Tests;

/// <summary>The provider folder built next to this test project, as for any consumer.</summary>
public sealed class RuntimeFolderTests
{
    private static readonly string Folder = Path.Combine(
        AppContext.BaseDirectory,
        "identityserver"
    );

    [Test]
    public async Task The_provider_folder_holds_only_the_runtime_closure()
    {
        var files = Directory
            .EnumerateFiles(Folder, "*", SearchOption.AllDirectories)
            .Select(f => Path.GetRelativePath(Folder, f).Replace('\\', '/'))
            .ToArray();
        await Assert.That(files).Contains("Aspire.IdentityServer.Server.dll");
        await Assert.That(files).Contains("Aspire.IdentityServer.Server.runtimeconfig.json");
        await Assert.That(files).Contains("Duende.IdentityServer.dll");
        await Assert
            .That(files.Where(f => f.EndsWith(".deps.json", StringComparison.Ordinal)))
            .IsEquivalentTo(["Aspire.IdentityServer.Server.deps.json"]);
        // Nothing of the consumer: its assemblies, Aspire, the test framework or the client helper.
        foreach (
            var foreign in new[]
            {
                "Aspire.Hosting",
                "TUnit",
                "Aspire.IdentityServer.Client",
                "Aspire.IdentityServer.UnitTests",
            }
        )
            await Assert
                .That(files)
                .DoesNotContain(f => f.StartsWith(foreign + ".", StringComparison.Ordinal));
        await Assert
            .That(files)
            .DoesNotContain(f => f.StartsWith("runtimes/", StringComparison.Ordinal));
    }

    [Test]
    public async Task The_deps_file_gives_the_versions_of_every_assembly_of_the_folder()
    {
        // The host compares them with the shared framework's copies and loads the newest. An
        // assembly without a version loses, even against an older copy.
        using var document = JsonDocument.Parse(
            await File.ReadAllTextAsync(
                Path.Combine(Folder, "Aspire.IdentityServer.Server.deps.json")
            )
        );
        var name = document
            .RootElement.GetProperty("runtimeTarget")
            .GetProperty("name")
            .GetString()!;
        var listed = document
            .RootElement.GetProperty("targets")
            .GetProperty(name)
            .EnumerateObject()
            .SelectMany(library => library.Value.GetProperty("runtime").EnumerateObject())
            .Select(asset =>
                $"{asset.Name} {asset.Value.GetProperty("assemblyVersion")} {asset.Value.GetProperty("fileVersion")}"
            );
        var assemblies = Directory
            .EnumerateFiles(Folder, "*.dll", SearchOption.AllDirectories)
            .Select(file =>
            {
                var version = FileVersionInfo.GetVersionInfo(file);
                return $"{Path.GetFileName(file)} {AssemblyName.GetAssemblyName(file).Version} {version.FileMajorPart}.{version.FileMinorPart}.{version.FileBuildPart}.{version.FilePrivatePart}";
            });
        await Assert.That(listed).IsEquivalentTo(assemblies);
    }

    [Test]
    public async Task The_runtime_rolls_forward_to_a_later_major_dotnet()
    {
        using var document = JsonDocument.Parse(
            await File.ReadAllTextAsync(
                Path.Combine(Folder, "Aspire.IdentityServer.Server.runtimeconfig.json")
            )
        );
        var options = document.RootElement.GetProperty("runtimeOptions");
        await Assert.That(options.GetProperty("rollForward").GetString()).IsEqualTo("Major");
    }
}
