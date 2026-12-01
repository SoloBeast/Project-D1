using System.Text.Json;
using DoodhDirect.Application.Common;
using DoodhDirect.Application.Identity;
using DoodhDirect.Application.Notifications;
using DoodhDirect.Application.Payments;
using DoodhDirect.Application.RefundReplacement;
using DoodhDirect.Domain.Catalogue;
using DoodhDirect.Domain.Customer;
using DoodhDirect.Domain.Deliveries;
using DoodhDirect.Domain.Identity;
using DoodhDirect.Domain.Orders;
using DoodhDirect.Domain.Payments;
using DoodhDirect.Domain.RefundReplacement;
using DoodhDirect.Domain.Setup;
using DoodhDirect.Domain.Subscriptions;
using DoodhDirect.Domain.Wallets;
using DoodhDirect.Application.MilkTesting;
using DoodhDirect.Infrastructure.Identity;
using DoodhDirect.Infrastructure.Notifications;
using DoodhDirect.Infrastructure.Payments;
using DoodhDirect.Infrastructure.Persistence;
using DoodhDirect.Infrastructure.RefundReplacement;
using DoodhDirect.Infrastructure.Setup;
using DoodhDirect.Infrastructure.Wallets;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace DoodhDirect.Api.IntegrationTests;

/// <summary>
/// Staff inbox fan-out for newly raised work: support staff and the dairy
/// manager are notified whenever a refund/replacement or vacation-refund
/// ticket is raised (not only at later workflow stages), and the dairy and
/// delivery managers are notified when a subscription activates into
/// assignable delivery work. Branch-scoped plus global assignments only;
/// unrelated branches, inactive users and unrelated roles are excluded.
/// </summary>
public sealed class TicketRaisedStaffNotificationTests
{
    [Fact]
    public async Task SubmitAsync_NotifiesSupportAndDairyManager_ForAllocatedBranch()
    {
        await using var harness = await StaffNotifyHarness.CreateAsync();
        await harness.DeliverOrderAsync();

        var result = await harness.SubmitOneTimeTicketAsync();

        var customerEvent = await harness.Db.NotificationEvents
            .AsNoTracking()
            .SingleAsync(x => x.EventType == NotificationEventTypes.RefundReplacementSubmitted
                && !x.EventKey.Contains(":staff:"));
        Assert.Equal(harness.Customer.Id, customerEvent.UserId);

        var staffEvents = await harness.Db.NotificationEvents
            .AsNoTracking()
            .Where(x => x.EventType == NotificationEventTypes.RefundReplacementSubmitted
                && x.EventKey.Contains(":staff:"))
            .ToListAsync();
        var staffIds = staffEvents.Select(x => x.UserId).ToHashSet();
        Assert.Equal(3, staffEvents.Count);
        Assert.Contains(harness.DairyManager.Id, staffIds);
        Assert.Contains(harness.Support.Id, staffIds);
        Assert.Contains(harness.GlobalSupport.Id, staffIds);
        Assert.DoesNotContain(harness.DeliveryManager.Id, staffIds);
        Assert.DoesNotContain(harness.OtherBranchSupport.Id, staffIds);
        Assert.DoesNotContain(harness.InactiveSupport.Id, staffIds);
        foreach (var staffEvent in staffEvents)
        {
            Assert.Equal(
                $"refund-replacement:{result.RequestId:N}:submitted:staff:{staffEvent.UserId}",
                staffEvent.EventKey);
            var payload = JsonDocument.Parse(staffEvent.PayloadJson);
            Assert.Equal(
                $"/staff/refund-replacements/{result.RequestId}",
                payload.RootElement.GetProperty("DeepLink").GetString());
            Assert.Contains(
                result.RequestNumber,
                payload.RootElement.GetProperty("Variables").GetProperty("message").GetString(),
                StringComparison.Ordinal);
        }
    }

    [Fact]
    public async Task FailTicket_NotifiesSupportAndDairyManager_OnAutomaticCreation()
    {
        await using var harness = await StaffNotifyHarness.CreateAsync();
        var delivery = await harness.SeedSubscriptionDeliveryAsync();

        var created = await harness.FailCreator.CreateOrReuseAsync(
            delivery,
            null,
            RefundReplacementSource.DeliveryFailed,
            null,
            harness.StaffActorId,
            harness.Now,
            CancellationToken.None,
            noServiceProvided: true);

        Assert.True(created.Created);
        // The creator stages audits and outbox events inside the caller's
        // transaction (production: DeliveryService.FailAsync); the test
        // commits them here, mirroring that caller responsibility.
        await harness.Db.SaveChangesAsync();
        var staffEvents = await harness.Db.NotificationEvents
            .AsNoTracking()
            .Where(x => x.EventType == NotificationEventTypes.RefundReplacementSubmitted
                && x.EventKey.Contains(":staff:"))
            .ToListAsync();
        var staffIds = staffEvents.Select(x => x.UserId).ToHashSet();
        Assert.Equal(3, staffEvents.Count);
        Assert.Contains(harness.DairyManager.Id, staffIds);
        Assert.Contains(harness.Support.Id, staffIds);
        Assert.Contains(harness.GlobalSupport.Id, staffIds);
        Assert.DoesNotContain(harness.DeliveryManager.Id, staffIds);
        Assert.Single(
            await harness.Db.NotificationEvents.AsNoTracking()
                .Where(x => x.EventType == NotificationEventTypes.RefundReplacementChoiceRequired)
                .ToListAsync());
    }

    [Fact]
    public async Task VacationCreation_NotifiesSupportAndDairyManager_ForReview()
    {
        await using var harness = await StaffNotifyHarness.CreateAsync();
        var subscription = await harness.SeedVacationSubscriptionAsync();
        await harness.SeedSubscriptionPaymentAsync(subscription);
        harness.AdvanceTo(new DateTime(2026, 8, 10, 9, 30, 0, DateTimeKind.Unspecified));

        var outcome = await harness.VacationService.ProcessSubscriptionAsync(
            subscription.PublicId, CancellationToken.None);

        Assert.True(outcome.RequestCreated);
        var staffEvents = await harness.Db.NotificationEvents
            .AsNoTracking()
            .Where(x => x.EventType == NotificationEventTypes.VacationRefundRequested
                && x.EventKey.Contains(":staff:"))
            .ToListAsync();
        var staffIds = staffEvents.Select(x => x.UserId).ToHashSet();
        Assert.Equal(3, staffEvents.Count);
        Assert.Contains(harness.DairyManager.Id, staffIds);
        Assert.Contains(harness.Support.Id, staffIds);
        Assert.Contains(harness.GlobalSupport.Id, staffIds);
        Assert.DoesNotContain(harness.DeliveryManager.Id, staffIds);
        Assert.DoesNotContain(harness.OtherBranchSupport.Id, staffIds);
        foreach (var staffEvent in staffEvents)
        {
            var payload = JsonDocument.Parse(staffEvent.PayloadJson);
            Assert.StartsWith(
                "/staff/vacation-refunds/",
                payload.RootElement.GetProperty("DeepLink").GetString(),
                StringComparison.Ordinal);
        }
        Assert.Contains(
            await harness.Db.NotificationEvents.AsNoTracking().ToListAsync(),
            x => x.EventType == NotificationEventTypes.VacationRefundRequested
                && !x.EventKey.Contains(":staff:")
                && x.UserId == harness.Customer.Id);
    }

    [Fact]
    public async Task SubscriptionActivation_NotifiesDairyAndDeliveryManagers_ForAssignment()
    {
        await using var harness = await StaffNotifyHarness.CreateAsync();
        var subscription = await harness.SeedActiveableSubscriptionAsync();
        await harness.SeedWalletAsync(1000m, "staff-notify-fund-1");

        var plan = await harness.PaymentService.CreateSubscriptionPlanAsync(
            harness.Customer.Id, subscription.Id, useWalletBalance: true,
            "staff-notify-plan-1", CancellationToken.None);

        Assert.Equal(PaymentStatus.Success, plan.Payment.Status);
        var staffEvents = await harness.Db.NotificationEvents
            .AsNoTracking()
            .Where(x => x.EventType == NotificationEventTypes.SubscriptionActivated
                && x.EventKey.Contains(":staff:"))
            .ToListAsync();
        var staffIds = staffEvents.Select(x => x.UserId).ToHashSet();
        Assert.Equal(2, staffEvents.Count);
        Assert.Contains(harness.DairyManager.Id, staffIds);
        Assert.Contains(harness.DeliveryManager.Id, staffIds);
        Assert.DoesNotContain(harness.Support.Id, staffIds);
        Assert.DoesNotContain(harness.OtherBranchDeliveryManager.Id, staffIds);
        foreach (var staffEvent in staffEvents)
        {
            Assert.Equal(
                $"/delivery-management/branch/{harness.Branch.Id}",
                JsonDocument.Parse(staffEvent.PayloadJson).RootElement
                    .GetProperty("DeepLink").GetString());
        }
        Assert.Contains(
            await harness.Db.NotificationEvents.AsNoTracking().ToListAsync(),
            x => x.EventType == NotificationEventTypes.SubscriptionActivated
                && !x.EventKey.Contains(":staff:")
                && x.UserId == harness.Customer.Id);
    }

    private sealed class StaffNotifyHarness : IAsyncDisposable
    {
        private readonly SqliteConnection connection;

        private StaffNotifyHarness(
            SqliteConnection connection,
            DoodhDirectDbContext db,
            TestClock clock,
            TestIndiaTimeProvider timeProvider,
            User customer,
            User dairyManager,
            User support,
            User globalSupport,
            User deliveryManager,
            User otherBranchSupport,
            User otherBranchDeliveryManager,
            User inactiveSupport,
            Branch branch,
            Branch otherBranch,
            Product product,
            Order order,
            Delivery delivery,
            RefundReplacementService ticketService,
            DeliveryFailTicketCreator failTicketCreator,
            VacationRefundService vacationService,
            PaymentService paymentService)
        {
            this.connection = connection;
            Db = db;
            Clock = clock;
            TimeProvider = timeProvider;
            Customer = customer;
            DairyManager = dairyManager;
            Support = support;
            GlobalSupport = globalSupport;
            DeliveryManager = deliveryManager;
            OtherBranchSupport = otherBranchSupport;
            OtherBranchDeliveryManager = otherBranchDeliveryManager;
            InactiveSupport = inactiveSupport;
            Branch = branch;
            Product = product;
            Order = order;
            Delivery = delivery;
            TicketService = ticketService;
            FailCreator = failTicketCreator;
            VacationService = vacationService;
            PaymentService = paymentService;
            StaffActorId = support.Id;
        }

        public DoodhDirectDbContext Db { get; }
        public TestClock Clock { get; }
        public TestIndiaTimeProvider TimeProvider { get; }
        public User Customer { get; }
        public User DairyManager { get; }
        public User Support { get; }
        public User GlobalSupport { get; }
        public User DeliveryManager { get; }
        public User OtherBranchSupport { get; }
        public User OtherBranchDeliveryManager { get; }
        public User InactiveSupport { get; }
        public Branch Branch { get; }
        public Product Product { get; }
        public Order Order { get; }
        public Delivery Delivery { get; }
        public RefundReplacementService TicketService { get; }
        public DeliveryFailTicketCreator FailCreator { get; }
        public VacationRefundService VacationService { get; }
        public PaymentService PaymentService { get; }
        public long StaffActorId { get; }
        public DateTime Now => Clock.Now;

        public void AdvanceTo(DateTime indiaLocalNow) =>
            Clock.Advance(indiaLocalNow - Clock.Now);

        public static async Task<StaffNotifyHarness> CreateAsync()
        {
            var connection = new SqliteConnection("Data Source=:memory:");
            await connection.OpenAsync();
            var options = new DbContextOptionsBuilder<DoodhDirectDbContext>()
                .UseSqlite(connection)
                .Options;
            var db = new DoodhDirectDbContext(options);
            await db.Database.EnsureCreatedAsync();
            await new IdentitySeedService(db).SeedAsync(CancellationToken.None);
            db.ChangeTracker.Clear();

            var branch = new Branch("MAIN", "Main Branch", "Bengaluru", "Karnataka", 12.9716m, 77.5946m);
            var otherBranch = new Branch("NORTH", "North Branch", "Bengaluru", "Karnataka", 13.0358m, 77.5970m);
            db.AddRange(branch, otherBranch);

            var customer = CreateUser(UserType.Customer, "Customer", "9999999999");
            var dairyManager = CreateUser(UserType.Employee, "Dairy Manager", "9000000001");
            var support = CreateUser(UserType.Employee, "Support", "9000000002");
            var globalSupport = CreateUser(UserType.Employee, "Global Support", "9000000003");
            var deliveryManager = CreateUser(UserType.Employee, "Delivery Manager", "9000000004");
            var otherBranchSupport = CreateUser(UserType.Employee, "Other Support", "9000000005");
            var otherBranchDeliveryManager = CreateUser(UserType.Employee, "Other Delivery", "9000000006");
            var inactiveSupport = CreateUser(UserType.Employee, "Inactive Support", "9000000007");
            db.AddRange(customer, dairyManager, support, globalSupport, deliveryManager,
                otherBranchSupport, otherBranchDeliveryManager, inactiveSupport);
            await db.SaveChangesAsync();

            var roles = await db.Roles.ToDictionaryAsync(x => x.Code);
            void Assign(User user, string roleCode, long? branchId) =>
                db.UserRoles.Add(new UserRole(user.Id, roles[roleCode].Id, branchId));
            Assign(dairyManager, AuthorizationCodes.DairyManager, branch.Id);
            Assign(support, AuthorizationCodes.CustomerSupport, branch.Id);
            Assign(globalSupport, AuthorizationCodes.CustomerSupport, null);
            Assign(deliveryManager, AuthorizationCodes.DeliveryManager, branch.Id);
            Assign(otherBranchSupport, AuthorizationCodes.CustomerSupport, otherBranch.Id);
            Assign(otherBranchDeliveryManager, AuthorizationCodes.DeliveryManager, otherBranch.Id);
            Assign(inactiveSupport, AuthorizationCodes.CustomerSupport, branch.Id);
            inactiveSupport.Deactivate();
            await db.SaveChangesAsync();

            db.NumberSeries.Add(new NumberSeries(
                RefundReplacementService.SeriesCode,
                "Customer refund/replacement request numbers",
                "RR/{NUMBER:000000}",
                1, 1, NumberSeriesResetPolicy.Never));
            db.NumberSeries.Add(new NumberSeries(
                VacationRefundService.SeriesCode,
                "Vacation-refund request numbers",
                "VR/{NUMBER:000000}",
                1, 1, NumberSeriesResetPolicy.Never));
            await new NumberSeriesSeedService(db)
                .EnsureScopedSubscriptionSeriesAsync(branch.Code, CancellationToken.None);
            await db.SaveChangesAsync();

            var address = new CustomerAddress(
                customer.Id, "Home", "1 Main Road", "Central", "Bengaluru", "Karnataka",
                "560001", "Customer", "9999999999", 12.9716m, 77.5946m);
            db.CustomerAddresses.Add(address);
            await db.SaveChangesAsync();

            var order = new Order(
                customer.Id, address.Id, branch.Id, "staff-notify-order-1", "ORD-STAFF-001",
                80m, 0m, branch.Code, branch.Name,
                address.Label, address.AddressLine1, address.AddressLine2, address.Locality,
                address.City, address.State, address.PinCode, address.Landmark,
                address.DeliveryInstructions, address.ContactName, address.ContactMobile,
                address.Latitude, address.Longitude);
            order.ConfirmPayment();
            db.Orders.Add(order);
            await db.SaveChangesAsync();

            var category = new ProductCategory("MILK", "Milk");
            category.Activate();
            db.ProductCategories.Add(category);
            await db.SaveChangesAsync();
            var product = new Product(category.Id, "MILK-001", "Fresh Milk", null, "litre", 100m);
            product.Activate();
            db.Add(product);
            await db.SaveChangesAsync();

            var now = new DateTime(2026, 7, 31, 9, 30, 0, DateTimeKind.Unspecified);
            var delivery = Delivery.ForOrder(
                order.Id, customer.Id, branch.Id, DateOnly.FromDateTime(now),
                order.OrderNumber, "Customer", customer.Mobile!,
                "1 Main Road, Central, Bengaluru, Karnataka 560001",
                null, address.Latitude, address.Longitude);
            delivery.Assign(support.Id, support.Id, now, null);
            db.Deliveries.Add(delivery);
            await db.SaveChangesAsync();

            var clock = new TestClock(now.AddMinutes(1));
            var timeProvider = new TestIndiaTimeProvider(clock);
            var eventWriter = new TestNotificationEventWriter(db, timeProvider);
            var numberSeriesService = new NumberSeriesService(db, timeProvider);
            var configurationService = new RefundReplacementConfigurationService(db, timeProvider);
            var ticketService = new RefundReplacementService(
                db, timeProvider, configurationService, numberSeriesService,
                new ThrowingMediaStorage(), eventWriter);
            var failTicketCreator = new DeliveryFailTicketCreator(
                db, configurationService, numberSeriesService,
                new ThrowingMediaStorage(), eventWriter);
            var vacationService = new VacationRefundService(
                db, timeProvider, numberSeriesService, eventWriter);

            var paymentOptions = Options.Create(new PaymentOptions
            {
                Provider = "Razorpay",
                Currency = "INR",
                PaymentExpiryMinutes = 15,
                RazorpayKeyId = "rzp_test_public",
                RazorpayKeySecret = "api-secret",
                MockSigningSecret = "unused"
            });
            var walletService = new WalletService(db, timeProvider, paymentOptions, eventWriter);
            var paymentService = new PaymentService(
                db, new ThrowingGateway(), walletService, timeProvider,
                paymentOptions, eventWriter);

            return new StaffNotifyHarness(
                connection, db, clock, timeProvider, customer, dairyManager, support,
                globalSupport, deliveryManager, otherBranchSupport, otherBranchDeliveryManager,
                inactiveSupport, branch, otherBranch, product, order, delivery, ticketService,
                failTicketCreator, vacationService, paymentService);
        }

        public async Task DeliverOrderAsync()
        {
            Delivery.PickUp(Support.Id, Clock.Now, null);
            Clock.Advance(TimeSpan.FromMinutes(1));
            Delivery.Start(Support.Id, Clock.Now);
            Clock.Advance(TimeSpan.FromMinutes(1));
            Delivery.Arrive(Support.Id, Clock.Now);
            Clock.Advance(TimeSpan.FromMinutes(1));
            Delivery.RecordOtpVerified(Support.Id, Clock.Now);
            Clock.Advance(TimeSpan.FromMinutes(1));
            Delivery.Complete(Support.Id, Clock.Now, null);
            await Db.SaveChangesAsync();
        }

        public Task<RefundReplacementRequestResult> SubmitOneTimeTicketAsync() =>
            TicketService.SubmitAsync(
                new RefundReplacementActor(Customer.Id, new HashSet<long>(), false),
                new SubmitRefundReplacementRequest(
                    Delivery.PublicId, RefundReplacementType.Refund,
                    "The delivered item was not satisfactory", null, null),
                CancellationToken.None,
                new SubmitRefundReplacementImage(
                    new MemoryStream([0xFF, 0xD8, 0xFF, 0xE0, 0x01], writable: false),
                    "proof.jpg", "image/jpeg", 5));

        public async Task<Delivery> SeedSubscriptionDeliveryAsync()
        {
            var scheduledDate = DateOnly.FromDateTime(Clock.Now.AddDays(1));
            var subscription = new Subscription(
                Customer.Id, Product.Id, (await Db.CustomerAddresses.SingleAsync(x => x.UserId == Customer.Id)).Id,
                Branch.Id, "staff-notify-fail-sub", scheduledDate, scheduledDate,
                1m, 80m, 1, Product.Sku, Product.Name, Product.UnitOfMeasure,
                Branch.Code, Branch.Name, "1 Main Road, Central, Bengaluru, Karnataka 560001");
            subscription.AddDelivery(scheduledDate);
            subscription.Activate(Clock.Now);
            Db.Subscriptions.Add(subscription);
            await Db.SaveChangesAsync();
            var occurrence = subscription.Deliveries.Single();
            var delivery = Delivery.ForSubscriptionOccurrence(
                occurrence.Id, Customer.Id, Branch.Id, occurrence.ScheduledDate,
                "SUB-FAIL-001", "Customer", Customer.Mobile!,
                "1 Main Road, Central, Bengaluru, Karnataka 560001",
                null, 12.9716m, 77.5946m);
            Db.Deliveries.Add(delivery);
            await Db.SaveChangesAsync();
            return await Db.Deliveries.SingleAsync(x => x.Id == delivery.Id);
        }

        public async Task<Subscription> SeedVacationSubscriptionAsync()
        {
            var termStart = new DateOnly(2026, 8, 1);
            var termEnd = new DateOnly(2026, 8, 8);
            var subscription = new Subscription(
                Customer.Id, Product.Id, (await Db.CustomerAddresses.SingleAsync(x => x.UserId == Customer.Id)).Id,
                Branch.Id, "staff-notify-vacation", termStart, termEnd,
                1m, 100m, 8, Product.Sku, Product.Name, Product.UnitOfMeasure,
                Branch.Code, Branch.Name, "1 Main Road, Central, Bengaluru, Karnataka 560001");
            for (var date = termStart; date <= termEnd; date = date.AddDays(1))
            {
                subscription.AddDelivery(date);
            }
            subscription.Activate(Clock.Now);
            Db.Subscriptions.Add(subscription);
            await Db.SaveChangesAsync();

            var tracked = await Db.Subscriptions
                .Include(x => x.Deliveries)
                .SingleAsync(x => x.Id == subscription.Id);
            foreach (var occurrence in tracked.Deliveries
                .Where(x => x.ScheduledDate >= new DateOnly(2026, 8, 2))
                .OrderBy(x => x.ScheduledDate))
            {
                tracked.Skip(occurrence, Clock.Now, TimeSpan.FromDays(1), SubscriptionSkipCause.Vacation);
            }
            tracked.MarkDelivered(
                tracked.Deliveries.Single(x => x.ScheduledDate == new DateOnly(2026, 8, 1)),
                Clock.Now);
            await Db.SaveChangesAsync();
            Db.ChangeTracker.Clear();
            return await Db.Subscriptions.AsNoTracking().SingleAsync(x => x.Id == subscription.Id);
        }

        public async Task SeedSubscriptionPaymentAsync(Subscription subscription)
        {
            var payment = Payment.CreateForSubscription(
                subscription.Id, Customer.Id, PaymentMethod.Wallet,
                subscription.PayableAmount, "INR",
                $"staff-notify-vacation-pay-{subscription.PublicId:N}",
                Clock.Now.AddMinutes(15));
            payment.Succeed(null, "WALLET", Clock.Now);
            Db.Payments.Add(payment);
            await Db.SaveChangesAsync();
            Db.ChangeTracker.Clear();
        }

        public async Task<Subscription> SeedActiveableSubscriptionAsync()
        {
            var termStart = DateOnly.FromDateTime(Clock.Now.AddDays(1));
            var subscription = new Subscription(
                Customer.Id, Product.Id, (await Db.CustomerAddresses.SingleAsync(x => x.UserId == Customer.Id)).Id,
                Branch.Id, "staff-notify-activation", termStart, termStart.AddDays(14),
                1m, 80m, 2, Product.Sku, Product.Name, Product.UnitOfMeasure,
                Branch.Code, Branch.Name, "1 Main Road, Central, Bengaluru, Karnataka 560001");
            Db.Subscriptions.Add(subscription);
            await Db.SaveChangesAsync();
            return subscription;
        }

        public async Task SeedWalletAsync(decimal amount, string idempotencyKey)
        {
            var wallet = await Db.Wallets.SingleOrDefaultAsync(x => x.CustomerId == Customer.Id);
            if (wallet is null)
            {
                wallet = new Wallet(Customer.Id, "INR");
                Db.Wallets.Add(wallet);
            }
            wallet.Credit(WalletTransactionType.TopUp, amount, idempotencyKey, "Wallet top-up", TimeProvider.Now);
            await Db.SaveChangesAsync();
        }

        public async ValueTask DisposeAsync()
        {
            await Db.DisposeAsync();
            await connection.DisposeAsync();
        }

        private static User CreateUser(UserType type, string name, string mobile)
        {
            var user = new User(type);
            user.SetProfile(name);
            user.SetContact(mobile, null);
            return user;
        }

        private sealed class ThrowingMediaStorage : IMediaStorage
        {
            public Dictionary<string, byte[]> Files { get; } = [];

            public async Task<StoredMediaResult> SaveAsync(
                string storageKey, Stream content, string contentType,
                CancellationToken cancellationToken)
            {
                using var buffered = new MemoryStream();
                await content.CopyToAsync(buffered, cancellationToken);
                Files.Add(storageKey, buffered.ToArray());
                return new StoredMediaResult(storageKey, contentType, buffered.Length);
            }

            public Task<StoredMediaContent> OpenReadAsync(
                string storageKey, CancellationToken cancellationToken) =>
                Files.TryGetValue(storageKey, out var content)
                    ? Task.FromResult(new StoredMediaContent(
                        new MemoryStream(content, writable: false), "image/jpeg", content.Length))
                    : throw new NotFoundException("The media was not found.");

            public Task DeleteIfExistsAsync(string storageKey, CancellationToken cancellationToken)
            {
                Files.Remove(storageKey);
                return Task.CompletedTask;
            }
        }

        private sealed class ThrowingGateway : IPaymentGateway
        {
            public string ProviderName => "Razorpay";
            public bool IsLive => true;
            public Task<string?> GetPublicKeyIdAsync(CancellationToken cancellationToken) =>
                throw new NotSupportedException("Wallet-only activation must not reach the gateway.");
            public Task<GatewayOrderResult> CreateOrderAsync(
                GatewayOrderRequest request, CancellationToken cancellationToken) =>
                throw new NotSupportedException("Wallet-only activation must not reach the gateway.");
            public Task<bool> VerifyPaymentSignatureAsync(
                string gatewayOrderId, string gatewayPaymentId,
                string signature, CancellationToken cancellationToken) =>
                throw new NotSupportedException();
            public Task<GatewayPaymentStatusResult> GetPaymentStatusAsync(
                string gatewayPaymentId, CancellationToken cancellationToken) =>
                throw new NotSupportedException();
            public Task<GatewayOrderPaymentsResult> GetPaymentsForOrderAsync(
                string gatewayOrderId, CancellationToken cancellationToken) =>
                throw new NotSupportedException();
            public Task<bool> VerifyWebhookSignatureAsync(
                ReadOnlySpan<byte> payload, string signature, CancellationToken cancellationToken) =>
                throw new NotSupportedException();
            public GatewayWebhookEvent ParseWebhook(ReadOnlySpan<byte> payload) =>
                throw new NotSupportedException();
            public Task<GatewayRefundResult> RefundAsync(
                string gatewayPaymentId, long amountMinor,
                string idempotencyKey, CancellationToken cancellationToken) =>
                throw new NotSupportedException();
        }
    }
}
