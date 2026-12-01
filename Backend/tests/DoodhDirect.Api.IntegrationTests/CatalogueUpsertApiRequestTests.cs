using System.Text.Json;
using DoodhDirect.Api.Controllers;

namespace DoodhDirect.Api.IntegrationTests;

/// <summary>
/// Regression tests for the admin product upsert HTTP contract.
///
/// The mobile app sends item-level Tax &amp; Charges assignments as
/// <c>applicableChargeIds</c> in the create/update body. That field was once
/// missing from <see cref="UpsertProductApiRequest"/>, so ASP.NET silently
/// discarded it and every product save wiped (or never wrote) the charge
/// mappings — the product list showed no taxes after reopening, and the
/// "Applicable on All" toggle stayed enabled with zero mappings to guard.
/// These tests deserialize the exact payload the app sends (web JSON
/// defaults, same as the API pipeline) and prove the ids survive mapping to
/// the application request.
/// </summary>
public sealed class CatalogueUpsertApiRequestTests
{
    private static readonly JsonSerializerOptions WebDefaults = new(JsonSerializerDefaults.Web);

    private const string MobilePayload = """
        {
          "sku": "MLK001",
          "name": "Cow Milk",
          "description": "Cow Milk",
          "categoryId": "11111111-1111-1111-1111-111111111111",
          "unitOfMeasure": "litre",
          "price": 60,
          "branchIds": ["22222222-2222-2222-2222-222222222222"],
          "applicableChargeIds": ["33333333-3333-3333-3333-333333333333"]
        }
        """;

    [Fact]
    public void UpsertProduct_BindsApplicableChargeIds_FromMobilePayload()
    {
        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(MobilePayload, WebDefaults);

        Assert.NotNull(apiRequest);
        Assert.Equal(
            new[] { Guid.Parse("33333333-3333-3333-3333-333333333333") },
            apiRequest!.ApplicableChargeIds);
    }

    [Fact]
    public void UpsertProduct_ForwardsApplicableChargeIds_ToApplicationRequest()
    {
        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(MobilePayload, WebDefaults);

        var applicationRequest = apiRequest!.ToApplicationRequest();

        Assert.Equal(
            new[] { Guid.Parse("33333333-3333-3333-3333-333333333333") },
            applicationRequest.ApplicableChargeIds);
    }

    [Fact]
    public void UpsertProduct_OmittedChargeIds_DefaultToNull()
    {
        const string payloadWithoutCharges = """
            {
              "sku": "MLK001",
              "name": "Cow Milk",
              "description": null,
              "categoryId": "11111111-1111-1111-1111-111111111111",
              "unitOfMeasure": "litre",
              "price": 60,
              "branchIds": ["22222222-2222-2222-2222-222222222222"]
            }
            """;

        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(payloadWithoutCharges, WebDefaults);

        Assert.NotNull(apiRequest);
        Assert.Null(apiRequest!.ApplicableChargeIds);
        Assert.Null(apiRequest.ToApplicationRequest().ApplicableChargeIds);
    }

    // -----------------------------------------------------------------
    // Location eligibility (`allowOrderOutsideBranchRadius`).
    //
    // Same class of defect as the charge ids above: the property was missing
    // from the DTO entirely, so the binder dropped it, the application request
    // received null, `ApplyOutsideRadiusFlag` preserved the stored value, and
    // the admin saw HTTP 200 with the switch reverting on refresh.
    // -----------------------------------------------------------------

    private const string MobilePayloadWithOutsideRadiusEnabled = """
        {
          "sku": "MLK001",
          "name": "Cow Milk",
          "description": "Cow Milk",
          "categoryId": "11111111-1111-1111-1111-111111111111",
          "unitOfMeasure": "litre",
          "price": 60,
          "branchIds": ["22222222-2222-2222-2222-222222222222"],
          "applicableChargeIds": [],
          "allowOrderOutsideBranchRadius": true
        }
        """;

    private const string MobilePayloadWithOutsideRadiusDisabled = """
        {
          "sku": "MLK001",
          "name": "Cow Milk",
          "description": "Cow Milk",
          "categoryId": "11111111-1111-1111-1111-111111111111",
          "unitOfMeasure": "litre",
          "price": 60,
          "branchIds": ["22222222-2222-2222-2222-222222222222"],
          "applicableChargeIds": [],
          "allowOrderOutsideBranchRadius": false
        }
        """;

    [Fact]
    public void UpsertProduct_BindsOutsideRadiusFlag_FromMobilePayload()
    {
        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(
            MobilePayloadWithOutsideRadiusEnabled, WebDefaults);

        Assert.NotNull(apiRequest);
        Assert.True(apiRequest!.AllowOrderOutsideBranchRadius);
        Assert.True(apiRequest.ToApplicationRequest().AllowOrderOutsideBranchRadius);
    }

    [Fact]
    public void UpsertProduct_ForwardsDisabledOutsideRadiusFlag_AsFalseNotNull()
    {
        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(
            MobilePayloadWithOutsideRadiusDisabled, WebDefaults);

        Assert.NotNull(apiRequest);
        // `false` must survive as an explicit value — treating it as "not
        // supplied" would make the flag impossible to turn off.
        Assert.False(apiRequest!.AllowOrderOutsideBranchRadius);
        Assert.False(apiRequest.ToApplicationRequest().AllowOrderOutsideBranchRadius);
    }

    [Fact]
    public void UpsertProduct_OmittedOutsideRadiusFlag_StaysNullSoUpdatePreserves()
    {
        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(MobilePayload, WebDefaults);

        Assert.NotNull(apiRequest);
        Assert.Null(apiRequest!.AllowOrderOutsideBranchRadius);
        Assert.Null(apiRequest.ToApplicationRequest().AllowOrderOutsideBranchRadius);
    }

    [Fact]
    public void UpsertProduct_ExplicitNullOutsideRadiusFlag_StaysNullSoUpdatePreserves()
    {
        const string payloadWithNullFlag = """
            {
              "sku": "MLK001",
              "name": "Cow Milk",
              "description": null,
              "categoryId": "11111111-1111-1111-1111-111111111111",
              "unitOfMeasure": "litre",
              "price": 60,
              "branchIds": ["22222222-2222-2222-2222-222222222222"],
              "allowOrderOutsideBranchRadius": null
            }
            """;

        var apiRequest = JsonSerializer.Deserialize<UpsertProductApiRequest>(payloadWithNullFlag, WebDefaults);

        Assert.NotNull(apiRequest);
        Assert.Null(apiRequest!.AllowOrderOutsideBranchRadius);
        Assert.Null(apiRequest.ToApplicationRequest().AllowOrderOutsideBranchRadius);
    }
}
