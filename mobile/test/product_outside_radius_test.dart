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

/// Location eligibility (`allowOrderOutsideBranchRadius`) is a product-level
/// flag with two admin entry points: the grid row's Outside radius switch and
/// the Edit product dialog. The dialog has no control for it and once omitted
/// the field from its draft entirely — a save through it would have cleared an
/// enabled flag as soon as the backend accepted the property. These tests pin
/// both paths to the value the admin sees on screen.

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

class _FakeCatalogueApi extends CatalogueRepository {
  _FakeCatalogueApi()
    : super(api: ApiClient(baseUrl: 'https://api.example.test'));

  List<CatalogueProduct> products = [];

  /// Every draft handed to create/update, so the test can assert the exact
  /// value the client would put on the wire.
  final List<ProductDraft> savedDrafts = [];

  @override
  Future<List<CatalogueProduct>> getAdminProducts(String accessToken) async =>
      products;

  @override
  Future<List<ProductCategory>> getAdminCategories(String accessToken) async =>
      [_category()];

  @override
  Future<List<CatalogueBranch>> getBranches(String accessToken) async => [
    _branch(),
  ];

  @override
  Future<CatalogueProduct> createProduct(
    ProductDraft draft,
    String accessToken,
  ) async {
    savedDrafts.add(draft);
    final saved = _product(
      publicId: 'p-${savedDrafts.length}',
      allowOutsideRadius: draft.allowOrderOutsideBranchRadius,
    );
    products = [...products, saved];
    return saved;
  }

  @override
  Future<CatalogueProduct> updateProduct(
    String productId,
    ProductDraft draft,
    String accessToken,
  ) async {
    savedDrafts.add(draft);
    final existing = products.singleWhere((item) => item.publicId == productId);
    final saved = _product(
      publicId: productId,
      sku: existing.sku,
      allowOutsideRadius: draft.allowOrderOutsideBranchRadius,
    );
    products = [
      for (final item in products)
        if (item.publicId == productId) saved else item,
    ];
    return saved;
  }
}

ProductCategory _category() => const ProductCategory(
  publicId: 'cat-1',
  code: 'MILK',
  name: 'Milk',
  description: null,
  isActive: true,
);

CatalogueBranch _branch() => const CatalogueBranch(
  publicId: 'b-1',
  code: 'MAIN',
  name: 'Main Branch',
  city: 'Bengaluru',
  state: 'Karnataka',
  isActive: true,
);

CatalogueProduct _product({
  String publicId = 'p-1',
  String sku = 'MILK-001',
  bool allowOutsideRadius = false,
}) => CatalogueProduct(
  publicId: publicId,
  sku: sku,
  name: 'Whole Milk',
  description: 'Fresh whole milk.',
  category: _category(),
  unitOfMeasure: 'litre',
  price: 60,
  isActive: true,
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

class _SeededSessionController extends SessionController {
  _SeededSessionController(this.session);

  final AuthSession session;

  @override
  SessionState build() => SessionState.authenticated(session);
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required _FakeCatalogueApi repository,
  required CatalogueProduct product,
}) async {
  repository.products = [product];
  final session = AuthSession(
    user: const AuthUser(
      publicUserId: 'admin-1',
      displayName: 'Admin User',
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
  );
  final container = ProviderContainer(
    overrides: [
      catalogueRepositoryProvider.overrideWithValue(repository),
      chargeRepositoryProvider.overrideWithValue(_FakeChargeMasterRepo()),
      sessionControllerProvider.overrideWith(
        () => _SeededSessionController(session),
      ),
    ],
  );
  addTearDown(container.dispose);
  // A tall, wide surface keeps the whole dialog and the 1480px product grid
  // (whose Outside radius column sits far right) on-screen without scrolling.
  await tester.binding.setSurfaceSize(const Size(1920, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: AdminCatalogueScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openDetailsDialog(
  WidgetTester tester,
  CatalogueProduct product,
) async {
  final detailsControl = find.byKey(
    ValueKey('admin-product-details-${product.publicId}'),
  );
  expect(detailsControl, findsOneWidget);
  await tester.ensureVisible(detailsControl);
  await tester.pumpAndSettle();
  await tester.tap(detailsControl);
  await tester.pumpAndSettle();
}

Finder _rowOutsideRadiusSwitch() => find.descendant(
  of: find.byTooltip('Allow orders outside branch radius'),
  matching: find.byType(Switch),
);

Future<void> _toggleRowOutsideRadius(WidgetTester tester) async {
  final control = _rowOutsideRadiusSwitch();
  expect(control, findsOneWidget);
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> _saveRow(WidgetTester tester, String sku) async {
  final save = find.byTooltip('Save $sku');
  expect(save, findsOneWidget);
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('edit dialog keeps an enabled outside-radius flag enabled', (
    tester,
  ) async {
    final repository = _FakeCatalogueApi();
    final product = _product(allowOutsideRadius: true);
    await _pumpScreen(tester, repository: repository, product: product);

    await _openDetailsDialog(tester, product);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(repository.savedDrafts, hasLength(1));
    final draft = repository.savedDrafts.single;
    expect(draft.allowOrderOutsideBranchRadius, isTrue);
    // The wire payload must carry the value, not just the Dart model.
    expect(draft.toJson()['allowOrderOutsideBranchRadius'], isTrue);
  });

  testWidgets('edit dialog keeps a disabled outside-radius flag disabled', (
    tester,
  ) async {
    final repository = _FakeCatalogueApi();
    final product = _product();
    await _pumpScreen(tester, repository: repository, product: product);

    await _openDetailsDialog(tester, product);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(repository.savedDrafts, hasLength(1));
    expect(repository.savedDrafts.single.allowOrderOutsideBranchRadius, isFalse);
  });

  testWidgets('grid row enables outside radius and sends it on save', (
    tester,
  ) async {
    final repository = _FakeCatalogueApi();
    final product = _product();
    await _pumpScreen(tester, repository: repository, product: product);

    expect(tester.widget<Switch>(_rowOutsideRadiusSwitch()).value, isFalse);

    await _toggleRowOutsideRadius(tester);
    expect(tester.widget<Switch>(_rowOutsideRadiusSwitch()).value, isTrue);

    await _saveRow(tester, product.sku);

    expect(repository.savedDrafts, hasLength(1));
    expect(repository.savedDrafts.single.allowOrderOutsideBranchRadius, isTrue);
    expect(
      repository.savedDrafts.single.toJson()['allowOrderOutsideBranchRadius'],
      isTrue,
    );
    // The saved value survives the post-save reload.
    expect(tester.widget<Switch>(_rowOutsideRadiusSwitch()).value, isTrue);
  });

  testWidgets('grid row disables an enabled outside radius and sends it', (
    tester,
  ) async {
    final repository = _FakeCatalogueApi();
    final product = _product(allowOutsideRadius: true);
    await _pumpScreen(tester, repository: repository, product: product);

    expect(tester.widget<Switch>(_rowOutsideRadiusSwitch()).value, isTrue);

    await _toggleRowOutsideRadius(tester);
    expect(tester.widget<Switch>(_rowOutsideRadiusSwitch()).value, isFalse);

    await _saveRow(tester, product.sku);

    expect(repository.savedDrafts, hasLength(1));
    expect(
      repository.savedDrafts.single.allowOrderOutsideBranchRadius,
      isFalse,
    );
    expect(
      repository.savedDrafts.single.toJson()['allowOrderOutsideBranchRadius'],
      isFalse,
    );
    expect(tester.widget<Switch>(_rowOutsideRadiusSwitch()).value, isFalse);
  });
}
