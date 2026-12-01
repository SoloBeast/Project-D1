import 'package:doodh_direct_mobile/core/network/api_client.dart';
import 'package:doodh_direct_mobile/core/widgets/customer_widgets.dart';
import 'package:doodh_direct_mobile/features/auth/auth_repository.dart';
import 'package:doodh_direct_mobile/features/auth/session_controller.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_models.dart';
import 'package:doodh_direct_mobile/features/customer/customer_controller.dart';
import 'package:doodh_direct_mobile/features/customer/customer_models.dart';
import 'package:doodh_direct_mobile/features/customer/customer_repository.dart';
import 'package:doodh_direct_mobile/features/orders/guest_cart_storage.dart';
import 'package:doodh_direct_mobile/features/orders/order_controller.dart';
import 'package:doodh_direct_mobile/features/orders/order_models.dart';
import 'package:doodh_direct_mobile/features/orders/order_repository.dart';
import 'package:doodh_direct_mobile/features/orders/order_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Regression tests: the checkout progress/total/preview footer is the final
/// section of the scrollable checkout content — never fixed — while the app
/// bottom navigation stays put.
void main() {
  group('checkout preview footer placement', () {
    testWidgets('footer lives at the end of the scroll content, not fixed',
        (tester) async {
      await _pumpCheckout(tester, width: 400);

      // The checkout Scaffold keeps ONLY the app navigation fixed.
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.bottomNavigationBar, isA<CustomerBottomNavigation>());

      // Progress + total + primary action share one scrollable with the
      // delivery address section (footer is the final section).
      final scrollable = tester.widget<Scrollable>(
        find
            .ancestor(
              of: find.text('Preview order'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scrollable, isNotNull);
      expect(
        find.descendant(
          of: find.byWidget(scrollable),
          matching: find.text('Delivery address'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byWidget(scrollable),
          matching: find.text('Total payable'),
        ),
        findsOneWidget,
      );

      // Ordering: delivery address comes before the preview action in the
      // scroll content, so the footer cannot overlay it.
      final deliveryDy = tester.getTopLeft(find.text('Delivery address')).dy;
      final previewDy = tester.getTopLeft(find.text('Preview order')).dy;
      expect(previewDy, greaterThan(deliveryDy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('scrolls to the bottom and previews with server values',
        (tester) async {
      final orderRepository = _FakeOrderRepository();
      await _pumpCheckout(
        tester,
        width: 360,
        height: 640,
        orderRepository: orderRepository,
      );

      await tester.scrollUntilVisible(
        find.text('Preview order'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Preview order'));
      await tester.pumpAndSettle();

      expect(orderRepository.previewCalls, 1);
      // The server quote renders in the summary section above the footer:
      // scroll it into view before asserting (short viewport).
      await tester.scrollUntilVisible(
        find.text('Whole Milk × 2'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Subtotal'), findsOneWidget);
      expect(find.text('₹120.00'), findsWidgets);
      expect(find.text('₹-10.00'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Place order · ₹110.00'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('320dp renders with no overflow', (tester) async {
      await _pumpCheckout(tester, width: 320, height: 1200);
      await tester.scrollUntilVisible(
        find.text('Preview order'),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Preview order'), findsOneWidget);
      expect(find.byType(CustomerBottomNavigation), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('360dp with 1.3x text keeps validation + loading intact',
        (tester) async {
      // Validation: no delivery selection disables the preview action.
      await _pumpCheckout(
        tester,
        width: 360,
        height: 1200,
        textScale: 1.3,
        addresses: const [],
      );
      await tester.scrollUntilVisible(
        find.text('Preview order'),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final button = tester.widget<FilledButton>(
        find
            .ancestor(
              of: find.text('Preview order'),
              matching: find.byType(FilledButton),
            )
            .first,
      );
      expect(button.onPressed, isNull);

      // Loading: a never-completing preview keeps the button busy with the
      // spinner shown and no overflow.
      final busyRepository = _FakeOrderRepository(neverCompletes: true);
      await _pumpCheckout(
        tester,
        width: 360,
        height: 1200,
        textScale: 1.3,
        orderRepository: busyRepository,
      );
      await tester.scrollUntilVisible(
        find.text('Preview order'),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Preview order'));
      await tester.pump();
      expect(busyRepository.previewCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      await tester.pumpAndSettle(const Duration(seconds: 31));
      expect(tester.takeException(), isNull);
    });

    testWidgets('main app navigation stays fixed and navigates',
        (tester) async {
      final router = (await _pumpCheckout(tester, width: 400)).$2;
      expect(find.byType(NavigationBar), findsOneWidget);
      for (final label in ['Home', 'Orders', 'Subscription', 'More']) {
        expect(find.text(label), findsWidgets);
      }
      await tester.tap(find.text('Orders'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/orders');
    });
  });
}

Future<({ProviderContainer $1, GoRouter $2})> _pumpCheckout(
  WidgetTester tester, {
  _FakeOrderRepository? orderRepository,
  List<CustomerAddress>? addresses,
  double width = 400,
  double height = 2200,
  double textScale = 1.0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.textScaleFactorTestValue = 1.0;
  });

  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(_AuthenticatedAuthRepository()),
      guestCartStorageProvider.overrideWithValue(
        GuestCartStorage(storage: _FakeFlutterSecureStorage()),
      ),
      orderRepositoryProvider.overrideWithValue(
        orderRepository ?? _FakeOrderRepository(),
      ),
      customerRepositoryProvider.overrideWithValue(
        _FakeCustomerRepository(
          addresses: addresses ?? [_addressHome],
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(sessionControllerProvider);
  await tester.pump(const Duration(milliseconds: 1));
  container.read(orderControllerProvider);
  await tester.pump(const Duration(milliseconds: 1));
  container.read(orderControllerProvider.notifier).setCartItem(_product, 2);
  await tester.pump(const Duration(milliseconds: 1));

  final router = GoRouter(
    initialLocation: '/checkout',
    routes: [
      GoRoute(
        path: '/checkout',
        builder: (context, state) => const CheckoutScreen(),
      ),
      GoRoute(
        path: '/catalogue',
        builder: (context, state) =>
            const Scaffold(body: Text('Catalogue target')),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home target')),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const Scaffold(body: Text('Orders target')),
      ),
      GoRoute(
        path: '/subscriptions',
        builder: (context, state) =>
            const Scaffold(body: Text('Subscriptions target')),
      ),
      GoRoute(
        path: '/more',
        builder: (context, state) => const Scaffold(body: Text('More target')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return ($1: container, $2: router);
}

class _AuthenticatedAuthRepository extends AuthRepository {
  @override
  Future<AuthSession?> restore() async => _session;

  @override
  Future<void> saveSession(AuthSession session) async {}

  @override
  Future<void> clear() async {}
}

class _FakeOrderRepository extends OrderRepository {
  _FakeOrderRepository({this.neverCompletes = false})
      : super(api: ApiClient(baseUrl: 'https://api.example.test'));

  final bool neverCompletes;
  int previewCalls = 0;

  @override
  Future<CheckoutPreview> preview(String token, CheckoutRequest request) {
    previewCalls += 1;
    if (neverCompletes) {
      return Future<CheckoutPreview>.delayed(
        const Duration(seconds: 30),
        () => _previewFrom(request),
      );
    }
    return Future.value(_previewFrom(request));
  }

  @override
  Future<OrderSummary> create(
    String token,
    CheckoutRequest request,
    String idempotencyKey,
  ) async =>
      _orderSummary();

  @override
  Future<List<OrderSummary>> getMine(String token) async => const [];

  @override
  Future<OrderSummary> get(String token, String orderId) async =>
      _orderSummary();
}

class _FakeCustomerRepository extends CustomerRepository {
  _FakeCustomerRepository({List<CustomerAddress>? addresses})
      : addresses = [...?addresses],
        super(api: ApiClient(baseUrl: 'https://api.example.test'));

  final List<CustomerAddress> addresses;

  @override
  Future<CustomerProfile> getProfile(String token) async => _profile;

  @override
  Future<List<CustomerAddress>> getAddresses(String token) async =>
      List<CustomerAddress>.unmodifiable(addresses);

  @override
  Future<CustomerBankDetail?> getBankDetail(String token) async => null;
}

class _FakeFlutterSecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      values[key];
}

const _product = CatalogueProduct(
  publicId: '00000000-0000-0000-0000-000000000030',
  sku: 'MILK-1L',
  name: 'Whole Milk',
  description: 'Fresh whole milk.',
  category: ProductCategory(
    publicId: '00000000-0000-0000-0000-000000000040',
    code: 'MILK',
    name: 'Milk',
    description: 'Fresh dairy products.',
    isActive: true,
  ),
  unitOfMeasure: 'litre',
  price: 60,
  isActive: true,
  branchAvailability: [
    BranchAvailability(
      branchId: '00000000-0000-0000-0000-000000000050',
      branchCode: 'CENTRAL',
      branchName: 'Central Dairy',
      isAvailable: true,
      maxDailyQuantity: 10,
    ),
  ],
);

const _profile = CustomerProfile(
  publicId: 'customer-1',
  firstName: 'Asha',
  lastName: 'Sharma',
  dateOfBirth: null,
  gender: null,
  alternateMobile: null,
  customerNumber: 'DD-C-0001',
);

const _addressHome = CustomerAddress(
  publicId: 'address-home',
  label: 'Home',
  addressLine1: '12 Market Road',
  addressLine2: 'Near Market',
  locality: 'Indiranagar',
  city: 'Bengaluru',
  state: 'Karnataka',
  pinCode: '560038',
  landmark: null,
  deliveryInstructions: null,
  contactName: 'Asha Sharma',
  contactMobile: '1234567890',
  latitude: 12.9716,
  longitude: 77.5946,
  isDefault: true,
  isActive: true,
);

final _session = AuthSession(
  user: const AuthUser(
    publicUserId: 'customer-1',
    displayName: 'Asha Sharma',
    email: 'asha@example.test',
    mobile: '9876543210',
    roles: ['CUSTOMER'],
    permissions: [],
    branchIds: [],
  ),
  accessToken: 'customer-token',
  refreshToken: 'refresh-token',
  accessTokenExpiresAtUtc: DateTime.utc(2099),
  refreshTokenExpiresAtUtc: DateTime.utc(2099, 2),
);

CheckoutPreview _previewFrom(CheckoutRequest request) => CheckoutPreview(
      addressId: request.addressId ?? 'manual-address',
      addressLabel: 'Home',
      addressLine1: '12 Market Road',
      addressLine2: 'Near Market',
      locality: 'Indiranagar',
      city: 'Bengaluru',
      state: 'Karnataka',
      pinCode: '560038',
      contactName: 'Asha Sharma',
      contactMobile: '1234567890',
      branchId: 'branch-1',
      branchCode: 'CENTRAL',
      branchName: 'Central Dairy',
      distanceKm: 2.5,
      items: [
        for (final item in request.items)
          CheckoutLine(
            productId: item.productId,
            productName: 'Whole Milk',
            sku: 'MILK-1L',
            unitOfMeasure: 'litre',
            quantity: item.quantity,
            unitPrice: 60,
            lineTotal: 60 * item.quantity,
          ),
      ],
      subtotal: 120,
      discountAmount: 10,
      payableAmount: 110,
    );

OrderSummary _orderSummary() => OrderSummary(
      publicId: 'order-1',
      orderNumber: 'DD-000001',
      type: 'OneTime',
      status: 'Confirmed',
      createdAt: DateTime.utc(2026, 8, 16, 9),
      addressLabel: 'Home',
      city: 'Bengaluru',
      branchName: 'Main Branch',
      items: const [
        OrderItem(
          productId: '00000000-0000-0000-0000-000000000030',
          productName: 'Whole Milk',
          sku: 'MILK-1L',
          unitOfMeasure: 'litre',
          quantity: 1,
          unitPrice: 60,
          lineTotal: 60,
        ),
      ],
      subtotal: 60,
      discountAmount: 0,
      payableAmount: 60,
      cancelledAt: null,
      paymentPublicId: 'payment-1',
      paymentStatus: 'Captured',
      gatewayPaymentId: null,
      deliveryPublicId: null,
      deliveryReferenceNumber: null,
      deliveryStatus: null,
    );
