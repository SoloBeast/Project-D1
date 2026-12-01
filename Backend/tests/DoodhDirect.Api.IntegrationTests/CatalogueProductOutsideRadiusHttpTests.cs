using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using DoodhDirect.Application.Abstractions;
using DoodhDirect.Application.Catalogue;
using DoodhDirect.Application.Identity;
using DoodhDirect.Domain.Catalogue;
using DoodhDirect.Domain.Identity;
using DoodhDirect.Infrastructure.Persistence;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

namespace DoodhDirect.Api.IntegrationTests;

/// <summary>
/// HTTP proof for the product-level location-eligibility flag
/// (<c>allowOrderOutsideBranchRadius</c>) through the real admin endpoints.
///
/// The flag is a product-level column (dbo.Product.AllowOrderOutsideBranchRadius),
/// distinct from per-branch <c>ProductBranch</c> availability. It was once
/// missing from the PATCH request DTO, so the binder silently dropped it: the
/// save answered 200 while the column kept its previous value and the following
/// GET returned the old flag. These tests drive PATCH/GET over HTTP with a real
/// bearer token, so a missing DTO property fails here instead of in the app.
/// </summary>
public sealed class CatalogueProductOutsideRadiusHttpTests
{
    private static int _counter;

    private static readonly JsonSerializerOptions WebDefaults = new(JsonSerializerDefaults.Web);

    /// <summary>
    /// Test host without background workers: they run on their own scopes against
    /// the single shared in-memory SQLite connection, and a worker cycle landing
    /// inside the catalogue service's serializable transaction surfaces as a
    /// spurious "nested transactions" failure. Nothing here depends on workers.
    /// </summary>
    private sealed class QuietCatalogueFactory : FoundationApiFactory
    {
        protected override void ConfigureWebHost(IWebHostBuilder builder)
        {
            base.ConfigureWebHost(builder);
            builder.ConfigureServices(services =>
            {
                var workers = services
                    .Where(descriptor => descriptor.ServiceType == typeof(IHostedService)
                        && descriptor.ImplementationType is not null
                        && typeof(BackgroundService).IsAssignableFrom(descriptor.ImplementationType))
                    .ToList();
                foreach (var worker in workers)
                {
                    services.Remove(worker);
                }
            });
        }
    }

    [Fact]
    public async Task AdminPatch_OutsideRadius_PersistsTrueAndFalse_AndPreservesWhenOmitted()
    {
        await using var factory = new QuietCatalogueFactory();
        var setup = await PrepareAsync(factory);
        using var client = BearerClient(factory, setup.Token);

        // 1. PATCH true — echoed by the save response and readable afterwards.
        using (var patched = await PatchAsync(client, setup, true))
        {
            Assert.Equal(HttpStatusCode.OK, patched.StatusCode);
            Assert.True(await ReadFlagAsync(patched));
        }

        Assert.True(await GetFlagAsync(client, setup.ProductId));

        // 2. PATCH false — the flag must be switchable back off.
        using (var patched = await PatchAsync(client, setup, false))
        {
            Assert.Equal(HttpStatusCode.OK, patched.StatusCode);
            Assert.False(await ReadFlagAsync(patched));
        }

        Assert.False(await GetFlagAsync(client, setup.ProductId));

        // 3. Omitted property preserves the stored false (never flips it).
        using (var patched = await PatchAsync(client, setup, null))
        {
            Assert.Equal(HttpStatusCode.OK, patched.StatusCode);
            Assert.False(await ReadFlagAsync(patched));
        }

        Assert.False(await GetFlagAsync(client, setup.ProductId));

        // 4. Omitting the property must also preserve an enabled true.
        using (var enabled = await PatchAsync(client, setup, true))
        {
            Assert.Equal(HttpStatusCode.OK, enabled.StatusCode);
        }

        using (var omitted = await PatchAsync(client, setup, null))
        {
            Assert.Equal(HttpStatusCode.OK, omitted.StatusCode);
            Assert.True(await ReadFlagAsync(omitted));
        }

        Assert.True(await GetFlagAsync(client, setup.ProductId));
    }

    [Fact]
    public async Task AdminPatch_OutsideRadius_IsWiredToTheProductRow_NotBranchAvailability()
    {
        await using var factory = new QuietCatalogueFactory();
        var setup = await PrepareAsync(factory);
        using var client = BearerClient(factory, setup.Token);

        using (var patched = await PatchAsync(client, setup, true))
        {
            Assert.Equal(HttpStatusCode.OK, patched.StatusCode);
        }

        using var response = await client.GetAsync(
            $"/api/v1/admin/products/{setup.ProductId:D}", CancellationToken.None);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);

        using var document = JsonDocument.Parse(
            await response.Content.ReadAsStringAsync(CancellationToken.None));
        var data = document.RootElement.GetProperty("data");
        Assert.True(data.GetProperty("allowOrderOutsideBranchRadius").GetBoolean());

        // Ownership proof: the flag is a product column, while per-branch
        // availability stays untouched (still one available branch, no quantity).
        var branches = data.GetProperty("branchAvailability");
        Assert.Equal(1, branches.GetArrayLength());
        var branch = branches[0];
        Assert.Equal(setup.BranchId, Guid.Parse(branch.GetProperty("branchId").GetString()!));
        Assert.True(branch.GetProperty("isAvailable").GetBoolean());
        Assert.Equal(JsonValueKind.Null, branch.GetProperty("maxDailyQuantity").ValueKind);
    }

    // -----------------------------------------------------------------
    // Harness.
    // -----------------------------------------------------------------

    private sealed record CatalogueSetup(
        string Token,
        Guid ProductId,
        Guid CategoryId,
        Guid BranchId,
        string Sku,
        string Name);

    private static HttpClient BearerClient(FoundationApiFactory factory, string token)
    {
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return client;
    }

    /// <summary>
    /// Seeds an active branch, an active category, a catalogue-manage admin and a
    /// product, then mints the admin's bearer token with the host's own
    /// <see cref="ITokenService"/> so it satisfies production validation.
    /// </summary>
    private static async Task<CatalogueSetup> PrepareAsync(FoundationApiFactory factory)
    {
        var n = Interlocked.Increment(ref _counter);
        await using var scope = factory.Services.CreateAsyncScope();
        var services = scope.ServiceProvider;
        var db = services.GetRequiredService<DoodhDirectDbContext>();
        var jwt = services.GetRequiredService<ITokenService>();
        var time = services.GetRequiredService<IIndiaTimeProvider>();
        var catalogue = services.GetRequiredService<ICatalogueService>();

        var branch = new Branch($"OUT{n}", $"Outside Radius Branch {n}", "Bengaluru", "Karnataka", 12.9m, 77.5m);
        var category = new ProductCategory($"MILK{n}", $"Milk {n}");
        category.Activate();
        db.Branches.Add(branch);
        db.ProductCategories.Add(category);

        var adminRole = new Role(AuthorizationCodes.SystemAdmin, "System Administrator");
        db.Roles.Add(adminRole);
        var readPermission = new Permission(AuthorizationCodes.CatalogueRead, "Catalogue read");
        var managePermission = new Permission(AuthorizationCodes.CatalogueManage, "Catalogue manage");
        db.Permissions.AddRange(readPermission, managePermission);
        await db.SaveChangesAsync();

        db.RolePermissions.AddRange(
            new RolePermission(adminRole.Id, readPermission.Id),
            new RolePermission(adminRole.Id, managePermission.Id));

        var admin = new User(UserType.SystemAdministrator);
        admin.SetProfile($"Catalogue Admin {n}");
        admin.SetContact($"+919{n:D9}"[..13], null);
        admin.AssignRole(adminRole, null);
        db.Users.Add(admin);
        await db.SaveChangesAsync();

        var sku = $"OUT-{n}";
        var name = $"Outside Radius Milk {n}";
        var product = await catalogue.CreateProductAsync(
            new UpsertProductRequest(
                sku,
                name,
                null,
                category.PublicId,
                "litre",
                60m,
                [branch.PublicId],
                ApplicableChargeIds: []),
            CancellationToken.None);

        var now = time.Now;
        var token = jwt.Create(
            admin,
            new UserSession(admin.Id, "outside-radius-device", null, null, null, null, now),
            [AuthorizationCodes.SystemAdmin],
            [AuthorizationCodes.CatalogueRead, AuthorizationCodes.CatalogueManage],
            [],
            now,
            admin.AuthorizationVersion).AccessToken;

        return new CatalogueSetup(token, product.PublicId, category.PublicId, branch.PublicId, sku, name);
    }

    /// <summary>
    /// Sends the admin upsert body. <paramref name="flag"/> null omits the
    /// property entirely, mirroring a client that does not send it.
    /// </summary>
    private static async Task<HttpResponseMessage> PatchAsync(
        HttpClient client,
        CatalogueSetup setup,
        bool? flag)
    {
        var payload = new Dictionary<string, object?>
        {
            ["sku"] = setup.Sku,
            ["name"] = setup.Name,
            ["description"] = null,
            ["categoryId"] = setup.CategoryId.ToString(),
            ["unitOfMeasure"] = "litre",
            ["price"] = 60,
            ["branchIds"] = new[] { setup.BranchId.ToString() },
            ["applicableChargeIds"] = Array.Empty<string>(),
        };
        if (flag.HasValue)
        {
            payload["allowOrderOutsideBranchRadius"] = flag.Value;
        }

        using var content = new StringContent(
            JsonSerializer.Serialize(payload, WebDefaults),
            Encoding.UTF8,
            "application/json");
        return await client.PatchAsync(
            $"/api/v1/admin/products/{setup.ProductId:D}", content, CancellationToken.None);
    }

    private static async Task<bool> GetFlagAsync(HttpClient client, Guid productId)
    {
        using var response = await client.GetAsync(
            $"/api/v1/admin/products/{productId:D}", CancellationToken.None);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return await ReadFlagAsync(response);
    }

    private static async Task<bool> ReadFlagAsync(HttpResponseMessage response)
    {
        using var document = JsonDocument.Parse(
            await response.Content.ReadAsStringAsync(CancellationToken.None));
        Assert.True(document.RootElement.GetProperty("success").GetBoolean());
        return document.RootElement
            .GetProperty("data")
            .GetProperty("allowOrderOutsideBranchRadius")
            .GetBoolean();
    }
}
