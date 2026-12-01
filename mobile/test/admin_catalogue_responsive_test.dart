import 'package:doodh_direct_mobile/core/network/api_client.dart';
import 'package:doodh_direct_mobile/features/auth/auth_repository.dart';
import 'package:doodh_direct_mobile/features/auth/session_controller.dart';
import 'package:doodh_direct_mobile/features/auth/session_state.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_models.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_repository.dart';
import 'package:doodh_direct_mobile/features/catalogue/catalogue_screens.dart';
import 'package:doodh_direct_mobile/features/setup/charge_controller.dart';
import 'package:doodh_direct_mobile/features/setup/charge_models.dart';
import 'package:doodh_direct_mobile/features/setup/charge_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Admin catalogue responsiveness: below the shared 1000dp wide breakpoint the
/// product table is replaced by product cards that keep every admin action
/// (edit dialog, active toggle, branch availability, outside radius) and the
/// pagination footer stays usable without horizontal scrolling.
class _FakeChargeMasterRepo implements ChargeRepository {
  @override
  Future<List<Charge>> list(String accessToken) async => const [];

  @override
  Future<Charge> create(String accessToken, CreateChargeRequest request) =>
      throw UnimplementedError();

  @override
  Future<void> delete(String accessToken, String publicId) =>
      throw UnimplementedError();

  @override
  Future<Charge> get(String accessToken, String publicId) =>
      throw UnimplementedError();

  @override
  Future<Charge> setActive(
    String accessToken,
    String publicId,
    bool isActive,
  ) => throw UnimplementedError();

  @override
  Future<Charge> setApplicability(
    String accessToken,
    String publicId,
    bool applicableOnAll,
  ) => throw UnimplementedError();

  @override
  Future<Charge> update(
    String accessToken,
    String publicId,
    UpdateChargeRequest request,
  ) => throw UnimplementedError();
}

const _milk = ProductCategory(
  publicId: 'cat-milk',
  code: 'MILK',
  name: 'Milk',
  description: 'Milk',
  isActive: true,
);

const _paneer = ProductCategory(
  publicId: 'cat-paneer',
  code: 'PANEER',
  name: 'Paneer',
  description: 'Paneer',
  isActive: true,
);

const _mainBranch = CatalogueBranch(
  publicId: 'b-1',
  code: 'MAIN',
  name: 'Main Branch',
  city: 'Bengaluru',
  state: 'Karnataka',
  isActive: true,
);

CatalogueProduct _product(
  int index, {
  bool isActive = true,
  String? imageUrl,
  bool allowOutsideRadius = false,
}) {
  final longName = index == 1;
  return CatalogueProduct(
    publicId: 'p-$index',
    sku: longName ? 'FRESH-BUFFALO-MILK-001' : 'SKU-$index',
    name: longName ? 'Fresh Buffalo Milk With A Very Long Name' : 'Product $index',
    description: 'Product $index description',
    category: index == 2 ? _paneer : _milk,
    unitOfMeasure: index == 2 ? 'kilogram' : 'litre',
    price: 60 + index.toDouble(),
    isActive: isActive,
    imageUrl: imageUrl,
    allowOrderOutsideBranchRadius: allowOutsideRadius,
    branchAvailability: const [
      BranchAvailability(
        branchId: 'b-1',
        branchCode: 'MAIN',
        branchName: 'Main Branch',
        isAvailable: true,
        maxDailyQuantity: null,
      ),
    ],
  );
}

/// Twelve seeded products so the pager has two pages (10 + 2), mirroring the
/// "1-10 of 57" shape from the approved design.
List<CatalogueProduct> _seededProducts() => [
  for (var index = 1; index <= 12; index++)
    _product(
      index,
      isActive: index != 3,
      imageUrl: index == 1 ? '/api/v1/products/p-1/image' : null,
    ),
];

class _FakeCatalogueRepo extends CatalogueRepository {
  _FakeCatalogueRepo({List<CatalogueProduct>? products})
    : products = products ?? _seededProducts(),
      super(api: ApiClient(baseUrl: 'https://api.example.test'));

  List<CatalogueProduct> products;

  /// Every create/update the screen issued, with the id the controller chose:
  /// `null` proves the mobile create path goes through `saveProduct(null, ...)`.
  final List<({String? productId, ProductDraft draft})> savedDrafts = [];
  final List<({String productId, bool isActive})> activeCalls = [];
  final List<BranchAvailabilityDraft> availabilityDrafts = [];

  @override
  Future<List<CatalogueProduct>> getAdminProducts(String accessToken) async =>
      products;

  @override
  Future<List<ProductCategory>> getAdminCategories(String accessToken) async =>
      const [_milk, _paneer];

  @override
  Future<List<CatalogueBranch>> getBranches(String accessToken) async =>
      const [_mainBranch];

  @override
  Future<CatalogueProduct> createProduct(
    ProductDraft draft,
    String accessToken,
  ) async {
    savedDrafts.add((productId: null, draft: draft));
    final created = _product(products.length + 1);
    products = [...products, created];
    return created;
  }

  @override
  Future<CatalogueProduct> updateProduct(
    String productId,
    ProductDraft draft,
    String accessToken,
  ) async {
    savedDrafts.add((productId: productId, draft: draft));
    final existing = products.firstWhere(
      (product) => product.publicId == productId,
    );
    final updated = CatalogueProduct(
      publicId: existing.publicId,
      sku: existing.sku,
      name: existing.name,
      description: existing.description,
      category: existing.category,
      unitOfMeasure: existing.unitOfMeasure,
      price: existing.price,
      isActive: existing.isActive,
      imageUrl: existing.imageUrl,
      allowOrderOutsideBranchRadius: draft.allowOrderOutsideBranchRadius,
      branchAvailability: existing.branchAvailability,
    );
    products = [
      for (final product in products)
        if (product.publicId == productId) updated else product,
    ];
    return updated;
  }

  @override
  Future<CatalogueProduct> setProductActive(
    String productId,
    bool isActive,
    String accessToken,
  ) async {
    activeCalls.add((productId: productId, isActive: isActive));
    final existing = products.firstWhere(
      (product) => product.publicId == productId,
    );
    final updated = CatalogueProduct(
      publicId: existing.publicId,
      sku: existing.sku,
      name: existing.name,
      description: existing.description,
      category: existing.category,
      unitOfMeasure: existing.unitOfMeasure,
      price: existing.price,
      isActive: isActive,
      imageUrl: existing.imageUrl,
      allowOrderOutsideBranchRadius: existing.allowOrderOutsideBranchRadius,
      branchAvailability: existing.branchAvailability,
    );
    products = [
      for (final product in products)
        if (product.publicId == productId) updated else product,
    ];
    return updated;
  }

  @override
  Future<CatalogueProduct> setBranchAvailability(
    String productId,
    BranchAvailabilityDraft draft,
    String accessToken,
  ) async {
    availabilityDrafts.add(draft);
    return products.firstWhere((product) => product.publicId == productId);
  }
}

class _SeededSession extends SessionController {
  @override
  SessionState build() => SessionState.authenticated(
    AuthSession(
      user: const AuthUser(
        publicUserId: 'admin-1',
        displayName: 'Admin',
        email: null,
        mobile: null,
        roles: ['SYSTEM_ADMIN'],
        permissions: ['CATALOGUE.MANAGE', 'SETUP.TAX_CHARGES.READ'],
        branchIds: [],
      ),
      accessToken: 'admin-token',
      refreshToken: 'refresh',
      accessTokenExpiresAtUtc: DateTime.utc(2099),
      refreshTokenExpiresAtUtc: DateTime.utc(2099, 2),
    ),
  );
}

Future<_FakeCatalogueRepo> _pumpAdminCatalogue(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  _FakeCatalogueRepo? repository,
}) async {
  final repo = repository ?? _FakeCatalogueRepo();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.binding.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.binding.platformDispatcher.clearTextScaleFactorTestValue);
  final container = ProviderContainer(
    overrides: [
      catalogueRepositoryProvider.overrideWithValue(repo),
      chargeRepositoryProvider.overrideWithValue(_FakeChargeMasterRepo()),
      sessionControllerProvider.overrideWith(_SeededSession.new),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: AdminCatalogueScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder _card(String productId) => find.byKey(ValueKey('product-card-$productId'));

Finder _cardControl(String prefix, String productId) =>
    find.byKey(ValueKey('$prefix-$productId'));

/// Every breakpoint below the desktop threshold must render cards — never the
/// 1480dp table — and must lay out without a RenderFlex overflow.
Future<void> _expectCardLayout(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
}) async {
  await _pumpAdminCatalogue(tester, size: size, textScale: textScale);
  expect(tester.takeException(), isNull);
  expect(_card('p-1'), findsOneWidget);
  // The desktop grid row (and its header cell) must be gone.
  expect(find.byKey(const ValueKey('product-p-1')), findsNothing);
  expect(find.text('Applicable Taxes'), findsNothing);
  expect(find.text('Outside radius'), findsWidgets);
}

void main() {
  group('admin catalogue responsive layout', () {
    testWidgets('320x640 renders product cards instead of the table', (
      tester,
    ) async {
      await _expectCardLayout(tester, size: const Size(320, 640));
    });

    testWidgets('360x740 renders product cards', (tester) async {
      await _expectCardLayout(tester, size: const Size(360, 740));
    });

    testWidgets('360x740 at 1.3 text scale stays overflow-free', (
      tester,
    ) async {
      await _expectCardLayout(
        tester,
        size: const Size(360, 740),
        textScale: 1.3,
      );
    });

    testWidgets('412x915 renders product cards', (tester) async {
      await _expectCardLayout(tester, size: const Size(412, 915));
    });

    testWidgets('768x1024 tablet renders product cards', (tester) async {
      await _expectCardLayout(tester, size: const Size(768, 1024));
    });

    testWidgets('1000x900 keeps the desktop table', (tester) async {
      await _pumpAdminCatalogue(tester, size: const Size(1000, 900));

      expect(tester.takeException(), isNull);
      expect(_card('p-1'), findsNothing);
      expect(find.byKey(const ValueKey('product-p-1')), findsOneWidget);
      expect(find.text('Applicable Taxes'), findsOneWidget);
      expect(find.text('Rows per page:'), findsOneWidget);
    });

    testWidgets('1280x900 keeps the desktop table and row actions', (
      tester,
    ) async {
      await _pumpAdminCatalogue(tester, size: const Size(1280, 900));

      expect(tester.takeException(), isNull);
      expect(_card('p-1'), findsNothing);
      expect(find.byKey(const ValueKey('product-p-1')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('admin-product-details-p-1')),
        findsOneWidget,
      );
      expect(find.byTooltip('Save SKU-1'), findsNothing);
      // The desktop footer keeps its rows-per-page control.
      expect(find.text('Rows per page:'), findsOneWidget);
      expect(find.text('1-10 of 12'), findsOneWidget);
    });

    testWidgets('card shows image, name, SKU, category, price and status', (
      tester,
    ) async {
      await _pumpAdminCatalogue(tester, size: const Size(360, 740));

      final card = _card('p-1');
      expect(
        find.descendant(of: card, matching: find.byType(Image)),
        findsOneWidget,
      );
      final name = tester.widget<Text>(
        find.descendant(
          of: card,
          matching: find.text('Fresh Buffalo Milk With A Very Long Name'),
        ),
      );
      expect(name.maxLines, 2);
      expect(name.overflow, TextOverflow.ellipsis);
      expect(
        find.descendant(
          of: card,
          matching: find.text('FRESH-BUFFALO-MILK-001'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Milk · litre')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('₹61.00 / litre')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Active')),
        findsWidgets,
      );
      // The inactive product reports its status instead of "Active".
      expect(
        find.descendant(of: _card('p-3'), matching: find.text('Inactive')),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: _card('p-2'),
          matching: find.text('Paneer · kilogram'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('edit action opens the product dialog', (tester) async {
      await _pumpAdminCatalogue(tester, size: const Size(360, 740));

      final edit = _cardControl('product-card-details', 'p-1');
      await tester.ensureVisible(edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();

      expect(find.text('Edit product'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      expect(
        tester.widget<TextField>(
          find.widgetWithText(TextField, 'Fresh Buffalo Milk With A Very Long Name'),
        ),
        isNotNull,
      );
    });

    testWidgets('mobile add product uses the dialog create path', (
      tester,
    ) async {
      final repo = await _pumpAdminCatalogue(
        tester,
        size: const Size(360, 740),
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Add product'));
      await tester.pumpAndSettle();

      // The dialog (not the desktop in-grid draft row) is the mobile creator.
      expect(find.text('Add product'), findsWidgets);
      expect(find.byKey(const ValueKey('product-draft')), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Mobile Added Product',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'SKU'),
        'MOB-001',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Price'),
        '45',
      );
      await tester.pumpAndSettle();

      // Branches are mandatory: pick MAIN in the multi-select.
      final branches = find.byKey(const ValueKey('product-dialog-branches'));
      await tester.ensureVisible(branches);
      await tester.pumpAndSettle();
      await tester.tap(branches);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('product-branch-option-b-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(repo.savedDrafts, hasLength(1));
      expect(repo.savedDrafts.single.productId, isNull);
      expect(repo.savedDrafts.single.draft.name, 'Mobile Added Product');
      expect(repo.savedDrafts.single.draft.sku, 'MOB-001');
      expect(repo.savedDrafts.single.draft.branchIds, contains('b-1'));
    });

    testWidgets('active toggle calls the repository and updates the card', (
      tester,
    ) async {
      final repo = await _pumpAdminCatalogue(
        tester,
        size: const Size(360, 740),
      );

      final toggle = _cardControl('product-card-active', 'p-1');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(repo.activeCalls, hasLength(1));
      expect(repo.activeCalls.single.productId, 'p-1');
      expect(repo.activeCalls.single.isActive, isFalse);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(
        find.descendant(of: _card('p-1'), matching: find.text('Inactive')),
        findsWidgets,
      );
    });

    testWidgets('branch availability action opens the availability dialog', (
      tester,
    ) async {
      await _pumpAdminCatalogue(tester, size: const Size(360, 740));

      final availability = _cardControl('product-card-availability', 'p-1');
      await tester.ensureVisible(availability);
      await tester.pumpAndSettle();
      await tester.tap(availability);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Configure branch availability'), findsOneWidget);
      expect(find.text('Available for customer orders'), findsOneWidget);
      expect(find.text('MAIN · Main Branch'), findsWidgets);
    });

    testWidgets('outside radius switch saves the flag through the draft', (
      tester,
    ) async {
      final repo = await _pumpAdminCatalogue(
        tester,
        size: const Size(360, 740),
      );

      final toggle = _cardControl('product-card-outside-radius', 'p-1');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(repo.savedDrafts, hasLength(1));
      final saved = repo.savedDrafts.single;
      expect(saved.productId, 'p-1');
      expect(saved.draft.allowOrderOutsideBranchRadius, isTrue);
      // The rest of the product is preserved by the same replace-semantics
      // draft the in-grid switch sends.
      expect(saved.draft.name, 'Fresh Buffalo Milk With A Very Long Name');
      expect(saved.draft.branchIds, contains('b-1'));
      expect(tester.widget<Switch>(toggle).value, isTrue);
    });

    testWidgets('mobile pagination slices pages and offers prev/next', (
      tester,
    ) async {
      await _pumpAdminCatalogue(tester, size: const Size(360, 740));

      expect(find.text('1-10 of 12'), findsOneWidget);
      expect(find.text('Page 1 of 2'), findsOneWidget);
      expect(_card('p-1'), findsOneWidget);
      expect(_card('p-11'), findsNothing);

      final next = find.byKey(const ValueKey('catalogue-page-next'));
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('11-12 of 12'), findsOneWidget);
      expect(find.text('Page 2 of 2'), findsOneWidget);
      expect(_card('p-11'), findsOneWidget);
      expect(_card('p-12'), findsOneWidget);
      expect(_card('p-1'), findsNothing);
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('catalogue-page-next')),
            )
            .onPressed,
        isNull,
      );

      final previous = find.byKey(const ValueKey('catalogue-page-previous'));
      await tester.ensureVisible(previous);
      await tester.pumpAndSettle();
      await tester.tap(previous);
      await tester.pumpAndSettle();

      expect(find.text('1-10 of 12'), findsOneWidget);
      expect(_card('p-1'), findsOneWidget);
    });

    testWidgets('mobile pager targets are at least 48dp', (tester) async {
      await _pumpAdminCatalogue(tester, size: const Size(360, 740));

      final next = find.byKey(const ValueKey('catalogue-page-next'));
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      final size = tester.getSize(next);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });
}
