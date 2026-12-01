import 'package:doodh_direct_mobile/features/auth/auth_repository.dart';
import 'package:doodh_direct_mobile/features/auth/security_screens.dart';
import 'package:doodh_direct_mobile/features/auth/session_controller.dart';
import 'package:doodh_direct_mobile/features/auth/session_state.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_controller.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_models.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_screens.dart';
import 'package:doodh_direct_mobile/features/deliveries/delivery_controller.dart';
import 'package:doodh_direct_mobile/features/deliveries/delivery_models.dart'
    as dm;
import 'package:doodh_direct_mobile/features/deliveries/delivery_screens.dart';
import 'package:doodh_direct_mobile/features/orders/order_controller.dart';
import 'package:doodh_direct_mobile/features/orders/order_models.dart';
import 'package:doodh_direct_mobile/features/orders/order_screens.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/refund_replacement_controller.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/refund_replacement_models.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/refund_replacement_screens.dart';
import 'package:doodh_direct_mobile/features/subscriptions/subscription_controller.dart';
import 'package:doodh_direct_mobile/features/subscriptions/subscription_models.dart';
import 'package:doodh_direct_mobile/features/subscriptions/subscription_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

// Responsive regression tests for the six approved UI fixes.
//
// Dimensions: 360dp width with 1.3x text scaling, 320dp width with normal
// scaling. Heights are tall (1200) so ListView content stays built while
// the narrow width still exercises wrapping/ellipsis.

const _tallHeight = 1200.0;

void _configureDisplay(
  WidgetTester tester, {
  required double width,
  required double textScale,
}) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, _tallHeight);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.textScaleFactorTestValue = 1.0;
  });
}

GoRouter _routerFor(Widget screen) => GoRouter(
  initialLocation: '/',
  routes: [GoRoute(path: '/', builder: (context, state) => screen)],
);

class _SeededSession extends SessionController {
  _SeededSession(this.session);
  final AuthSession session;
  @override
  SessionState build() => SessionState.authenticated(session);
}

AuthSession _session({
  List<String> permissions = const [],
  List<int> branchIds = const [7],
  List<AuthUserBranchInfo> branchDetails = const [],
}) => AuthSession(
  user: AuthUser(
    publicUserId: 'user-1',
    displayName: 'Test User',
    email: 'customer@example.test',
    mobile: '9876543210',
    roles: const ['CUSTOMER'],
    permissions: permissions,
    branchIds: branchIds,
    branchDetails: branchDetails,
  ),
  accessToken: 'token',
  refreshToken: 'refresh',
  accessTokenExpiresAtUtc: DateTime.utc(2099),
  refreshTokenExpiresAtUtc: DateTime.utc(2099, 2),
);

class _SeededCatalogue extends CatalogueController {
  _SeededCatalogue(this.seed);
  CatalogueState seed;
  @override
  CatalogueState build() => seed;
  @override
  Future<void> load() async {}
  @override
  void setSearchQuery(String query) {
    seed = seed.copyWith(searchQuery: query);
    state = seed;
  }

  @override
  Future<void> selectCategory(String? categoryId) async {}
  @override
  void clearFilters() {
    seed = seed.copyWith(searchQuery: '');
    state = seed;
  }
}

class _SeededOrder extends OrderController {
  _SeededOrder(this.seed);
  final OrderState seed;
  @override
  OrderState build() => seed;
  @override
  Future<void> loadOrders() async {}
}

class _SeededDelivery extends DeliveryController {
  _SeededDelivery(this.seed);
  final DeliveryState seed;
  @override
  DeliveryState build() => seed;
  @override
  Future<void> loadCustomerDeliveries() async {}
  @override
  Future<void> loadBranch(
    int branchId, {
    DateTime? date,
    dm.DeliveryStatus? status,
    dm.DeliverySourceType? sourceType,
    dm.SubscriptionDeliverySlot? slot,
  }) async {}
  @override
  Future<void> loadMissedOccurrences(int branchId) async {}
}

class _SeededRefund extends RefundReplacementController {
  _SeededRefund(this.seed);
  final RefundReplacementState seed;
  @override
  RefundReplacementState build() => seed;
  @override
  Future<void> loadStaffPage({
    int? branchId,
    RefundReplacementStatus? status,
    int page = 1,
    int pageSize = 20,
  }) async {}
  @override
  Future<void> loadStaffRequest(String requestId) async {}
}

class _SeededSubscription extends SubscriptionController {
  _SeededSubscription(this.seed);
  final SubscriptionState seed;
  @override
  SubscriptionState build() => seed;
  @override
  Future<void> loadSubscriptions() async {}
  @override
  Future<void> loadSubscription(String subscriptionId) async {}
  @override
  Future<void> loadCalendar(String subscriptionId) async {}
}

const _milkCategory = ProductCategory(
  publicId: 'cat-milk',
  code: 'MILK',
  name: 'Milk',
  description: 'Milk',
  isActive: true,
);

const _paneerCategory = ProductCategory(
  publicId: 'cat-paneer',
  code: 'PANEER',
  name: 'Paneer',
  description: 'Paneer',
  isActive: true,
);

CatalogueProduct _product(String id, String name, ProductCategory category) =>
    CatalogueProduct(
      publicId: id,
      sku: 'SKU-$id',
      name: name,
      description: 'Description for $name',
      category: category,
      unitOfMeasure: 'litre',
      price: 60,
      isActive: true,
      branchAvailability: const [],
    );

OrderSummary _order({
  required String publicId,
  required String orderNumber,
  required String status,
  String? paymentStatus,
  String? deliveryStatus,
  String addressLabel = 'Home',
  String city = 'Pune',
}) => OrderSummary(
  publicId: publicId,
  orderNumber: orderNumber,
  type: 'OneTime',
  status: status,
  createdAt: DateTime(2026, 10, 16, 10, 30),
  addressLabel: addressLabel,
  city: city,
  branchName: 'Central Dairy',
  items: const [
    OrderItem(
      productId: 'p-1',
      productName: 'Fresh Buffalo Milk',
      sku: 'MILK-1L',
      unitOfMeasure: 'litre',
      quantity: 2,
      unitPrice: 68.5,
      lineTotal: 137,
    ),
  ],
  subtotal: 137,
  discountAmount: 0,
  payableAmount: 149.5,
  cancelledAt: null,
  paymentPublicId: 'pay-1',
  paymentStatus: paymentStatus,
  gatewayPaymentId: 'gw-1',
  deliveryPublicId: 'del-1',
  deliveryReferenceNumber: 'DLV-1',
  deliveryStatus: deliveryStatus,
  cancellation: null,
  containsMilkItems: true,
);

SubscriptionDetails _subscription(String productName) => SubscriptionDetails(
  publicId: 'subscription-1',
  status: SubscriptionStatus.active,
  productId: 'product-1',
  productSku: 'MILK-1L',
  productName: productName,
  unitOfMeasure: 'litre',
  quantity: 12.5,
  unitPrice: 65,
  payableAmount: 1950,
  startDate: DateTime(2026, 9, 1),
  endDate: DateTime(2026, 9, 30),
  totalEntitlement: 30,
  usedEntitlement: 6,
  remainingEntitlement: 24,
  addressId: 'address-1',
  address: 'Home, 1 Main Street, Pune 411001',
  branchId: 'branch-1',
  branchCode: 'CENTRAL',
  branchName: 'Central Dairy',
  schedules: const [
    SubscriptionSchedule(
      dayOfWeek: DeliveryWeekday.monday,
      slot: SubscriptionDeliverySlot.morning,
    ),
    SubscriptionSchedule(
      dayOfWeek: DeliveryWeekday.wednesday,
      slot: SubscriptionDeliverySlot.morning,
    ),
    SubscriptionSchedule(
      dayOfWeek: DeliveryWeekday.friday,
      slot: SubscriptionDeliverySlot.morning,
    ),
  ],
  activatedAt: DateTime(2026, 9, 1),
  pausedAt: null,
  cancelledAt: null,
  completedAt: null,
  createdAt: DateTime(2026, 9, 1),
);

void main() {
  group('humanizeOrderStatus', () {
    test('maps known API values to readable labels', () {
      expect(humanizeOrderStatus('OutForDelivery'), 'Out for delivery');
      expect(humanizeOrderStatus('out_for_delivery'), 'Out for delivery');
      expect(humanizeOrderStatus('Success'), 'Paid');
      expect(humanizeOrderStatus('PendingPayment'), 'Pending');
      expect(humanizeOrderStatus('Cancelled'), 'Cancelled');
    });

    test('falls back to title-cased split for unknown values', () {
      expect(humanizeOrderStatus('someNewStatus'), 'Some New Status');
      expect(
        humanizeOrderStatus('AwaitingPartnerPickup'),
        'Awaiting Partner Pickup',
      );
    });
  });

  group('catalogue', () {
    Future<void> pumpCatalogue(WidgetTester tester) async {
      final router = _routerFor(const ProductCatalogueScreen());
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionControllerProvider.overrideWith(
              () => _SeededSession(_session()),
            ),
            catalogueControllerProvider.overrideWith(
              () => _SeededCatalogue(
                CatalogueState(
                  products: [
                    _product('p-1', 'Fresh Cow Milk 1 Litre', _milkCategory),
                    _product('p-2', 'Fresh Paneer 200g', _paneerCategory),
                  ],
                  categories: const [_milkCategory, _paneerCategory],
                ),
              ),
            ),
            orderControllerProvider.overrideWith(
              () => _SeededOrder(const OrderState()),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('360dp 1.3x: no Available Now, search/categories/count stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 360, textScale: 1.3);
      await pumpCatalogue(tester);

      expect(find.text('Available Now'), findsNothing);
      expect(find.byKey(const ValueKey('catalogue-search')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalogue-category-rail')),
        findsOneWidget,
      );
      expect(find.textContaining('products ·'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp 1x: no Available Now, search/categories/count stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 320, textScale: 1.0);
      await pumpCatalogue(tester);

      expect(find.text('Available Now'), findsNothing);
      expect(find.byKey(const ValueKey('catalogue-search')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('catalogue-category-rail')),
        findsOneWidget,
      );
      expect(find.textContaining('products ·'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('login and security', () {
    const longEmail =
        'very.long.customer.email.address.for.narrow.screen.testing@example.test';
    const longMobile = '98765432109876543210';
    const pendingEmail =
        'pending.very.long.email.address.for.testing@example.test';
    const pendingMobile = '91234567809876543210';

    Future<void> pumpSecurity(WidgetTester tester) async {
      final user = AuthUser(
        publicUserId: 'customer-1',
        displayName: 'Customer User',
        email: longEmail,
        mobile: longMobile,
        roles: const ['CUSTOMER'],
        permissions: const [],
        branchIds: const [1],
        emailVerified: false,
        hasPassword: true,
        pendingEmail: pendingEmail,
        pendingMobile: pendingMobile,
      );
      final session = AuthSession(
        user: user,
        accessToken: 'token',
        refreshToken: 'refresh',
        accessTokenExpiresAtUtc: DateTime.utc(2099),
        refreshTokenExpiresAtUtc: DateTime.utc(2099, 2),
      );
      final router = _routerFor(const LoginSecurityScreen());
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionControllerProvider.overrideWith(
              () => _SeededSession(session),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('360dp 1.3x: long values wrap, pending stays, actions stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 360, textScale: 1.3);
      await pumpSecurity(tester);

      await tester.scrollUntilVisible(
        find.text(longEmail),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(longEmail), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(longMobile),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(longMobile), findsOneWidget);
      expect(find.textContaining('Pending confirmation'), findsWidgets);
      expect(find.text('Pending'), findsWidgets);
      expect(find.byTooltip('Change mobile'), findsOneWidget);
      expect(find.byTooltip('Change email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp 1x: long values wrap, pending stays, actions stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 320, textScale: 1.0);
      await pumpSecurity(tester);

      expect(find.text(longEmail), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(longMobile),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(longMobile), findsOneWidget);
      expect(find.textContaining('Pending confirmation'), findsWidgets);
      expect(find.byTooltip('Change mobile'), findsOneWidget);
      expect(find.byTooltip('Change email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('delivery management', () {
    const longBranch =
        'Sri Lakshmi Narasimha Dairy Farms Hadapsar Branch Number Nine Extended';
    Future<void> pumpDelivery(WidgetTester tester) async {
      final router = _routerFor(const DeliveryManagementScreen(branchId: 7));
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionControllerProvider.overrideWith(
              () => _SeededSession(
                _session(
                  permissions: const ['DELIVERIES.ASSIGN_BRANCH'],
                  branchDetails: const [
                    AuthUserBranchInfo(id: 7, code: 'DB0009', name: longBranch),
                  ],
                ),
              ),
            ),
            deliveryControllerProvider.overrideWith(
              () => _SeededDelivery(const DeliveryState()),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('360dp 1.3x: long branch title ellipsizes, actions stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 360, textScale: 1.3);
      await pumpDelivery(tester);

      expect(find.text('$longBranch deliveries'), findsOneWidget);
      expect(find.byTooltip('Choose date'), findsOneWidget);
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(
        find.byTooltip('Generate Subscription Deliveries'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp 1x: long branch title ellipsizes, actions stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 320, textScale: 1.0);
      await pumpDelivery(tester);

      expect(find.text('$longBranch deliveries'), findsOneWidget);
      expect(find.byTooltip('Choose date'), findsOneWidget);
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(
        find.byTooltip('Generate Subscription Deliveries'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('refund replacement staff list', () {
    Future<void> pumpStaffList(WidgetTester tester) async {
      final router = _routerFor(const StaffRefundReplacementListScreen());
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionControllerProvider.overrideWith(
              () => _SeededSession(
                _session(
                  permissions: const ['REFUND_REPLACEMENT.MANAGE_BRANCH'],
                ),
              ),
            ),
            refundReplacementControllerProvider.overrideWith(
              () => _SeededRefund(const RefundReplacementState()),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('360dp 1.3x: narrow title does not overflow, filters stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 360, textScale: 1.3);
      await pumpStaffList(tester);

      expect(find.text('Refund / replacement requests'), findsOneWidget);
      expect(find.byTooltip('Filter by date'), findsOneWidget);
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp 1x: narrow title does not overflow, filters stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 320, textScale: 1.0);
      await pumpStaffList(tester);

      expect(find.text('Refund / replacement requests'), findsOneWidget);
      expect(find.byTooltip('Filter by date'), findsOneWidget);
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('one-time orders', () {
    const longReference = 'ORD-DB0001-26-27-000001-VERY-LONG-REFERENCE-1234567890';
    const longAddress =
        'Flat 1204, Tower B, Lotus Residency, Very Long Address Line One Near Big Circle';
    const longCity = 'Pune With A Very Long City Name For Wrapping Tests';

    Future<void> pumpOrders(WidgetTester tester) async {
      final router = _routerFor(const OrderHistoryScreen());
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionControllerProvider.overrideWith(
              () => _SeededSession(_session()),
            ),
            orderControllerProvider.overrideWith(
              () => _SeededOrder(
                OrderState(
                  orders: [
                    _order(
                      publicId: 'order-long-1',
                      orderNumber: longReference,
                      status: 'OutForDelivery',
                      paymentStatus: 'Success',
                      deliveryStatus: 'OutForDelivery',
                      addressLabel: longAddress,
                      city: longCity,
                    ),
                    _order(
                      publicId: 'order-unknown-2',
                      orderNumber: 'ORD-UNKNOWN-0002',
                      status: 'AwaitingPartnerPickup',
                      paymentStatus: 'SomethingCustom',
                      deliveryStatus: 'CustomDeliveryState',
                    ),
                  ],
                ),
              ),
            ),
            deliveryControllerProvider.overrideWith(
              () => _SeededDelivery(const DeliveryState()),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      '360dp 1.3x: known mappings, fallback, long fields, no overflow',
      (tester) async {
        _configureDisplay(tester, width: 360, textScale: 1.3);
        await pumpOrders(tester);

        expect(find.textContaining('Out for delivery'), findsWidgets);
        expect(find.textContaining('Payment: Paid'), findsWidgets);
        expect(find.text(longReference), findsOneWidget);
        expect(find.textContaining('Awaiting Partner Pickup'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '320dp 1x: known mappings, fallback, long fields, no overflow',
      (tester) async {
        _configureDisplay(tester, width: 320, textScale: 1.0);
        await pumpOrders(tester);

        expect(find.textContaining('Out for delivery'), findsWidgets);
        expect(find.textContaining('Payment: Paid'), findsWidgets);
        expect(find.text(longReference), findsOneWidget);
        expect(find.textContaining('Awaiting Partner Pickup'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('subscription orders', () {
    const longProduct =
        'Fresh Buffalo A2 Desi Cow Milk With Extra Long Product Name For Narrow Screen Wrapping Tests';
    Future<void> pumpSubscriptions(WidgetTester tester) async {
      final router = _routerFor(const SubscriptionListScreen());
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionControllerProvider.overrideWith(
              () => _SeededSession(_session()),
            ),
            subscriptionControllerProvider.overrideWith(
              () => _SeededSubscription(
                SubscriptionState(subscriptions: [_subscription(longProduct)]),
              ),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('360dp 1.3x: long product wraps, pill and details stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 360, textScale: 1.3);
      await pumpSubscriptions(tester);

      expect(find.text(longProduct), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp 1x: long product wraps, pill and details stay', (
      tester,
    ) async {
      _configureDisplay(tester, width: 320, textScale: 1.0);
      await pumpSubscriptions(tester);

      expect(find.text(longProduct), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
