import 'package:doodh_direct_mobile/core/network/api_client.dart';
import 'package:doodh_direct_mobile/features/auth/auth_repository.dart';
import 'package:doodh_direct_mobile/features/auth/session_controller.dart';
import 'package:doodh_direct_mobile/features/auth/session_state.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/staff_vacation_refund_screens.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/vacation_refund_controller.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/vacation_refund_models.dart';
import 'package:doodh_direct_mobile/features/refund_replacement/vacation_refund_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Focused tests for the read-only staff vacation-refund inspection section.
// Uses only the existing authorized staff payload (VacationRefundRequest);
// no subscription APIs, no backend changes.
//
// The inspection section sits below the request card in a tall ListView, so
// tests scroll it into view first (also exercising narrow-width layout).

VacationRefundRequest _request({
  String status = 'Pending',
  String subscriptionPublicId = 'sub-abc-123',
  String currency = 'INR',
  double gross = 100.0,
  double total = 500.0,
  double payable = 500.0,
  double deduction = 0.0,
  int entitlement = 7,
  int occurrences = 5,
  bool isEmployeeOriginated = false,
}) => VacationRefundRequest(
  requestId: 'req-1',
  requestNumber: 'VR/000001',
  subscriptionPublicId: subscriptionPublicId,
  customerId: 55,
  customerName: 'Asha Rao',
  customerMobile: '9876543210',
  branchId: 7,
  branchCode: 'BR-07',
  branchName: 'Bengaluru Dairy',
  reason: 'Customer vacation',
  status: VacationRefundStatus.parse(status),
  occurrenceCount: occurrences,
  grossPerOccurrence: gross,
  totalAmount: total,
  deductionPercentage: deduction,
  payableAmountSnapshot: payable,
  totalEntitlementSnapshot: entitlement,
  currency: currency,
  submittedAt: DateTime(2026, 10, 28, 9, 30),
  occurrences: const [],
  isEmployeeOriginated: isEmployeeOriginated,
);

final _managerSession = AuthSession(
  user: const AuthUser(
    publicUserId: 'staff-1',
    displayName: 'Dairy Manager',
    email: null,
    mobile: '9999999999',
    roles: ['DAIRY_MANAGER'],
    permissions: [
      'REFUND_REPLACEMENT.READ_BRANCH',
      'REFUND_REPLACEMENT.MANAGE_BRANCH',
    ],
    branchIds: [7],
  ),
  accessToken: 'manager-token',
  refreshToken: 'refresh-token',
  accessTokenExpiresAtUtc: DateTime.utc(2099),
  refreshTokenExpiresAtUtc: DateTime.utc(2099, 2),
);

final _readOnlySession = AuthSession(
  user: const AuthUser(
    publicUserId: 'staff-2',
    displayName: 'Delivery Manager',
    email: null,
    mobile: '9999999998',
    roles: ['DELIVERY_MANAGER'],
    permissions: ['REFUND_REPLACEMENT.READ_BRANCH'],
    branchIds: [7],
  ),
  accessToken: 'reader-token',
  refreshToken: 'refresh-token',
  accessTokenExpiresAtUtc: DateTime.utc(2099),
  refreshTokenExpiresAtUtc: DateTime.utc(2099, 2),
);

Future<void> _pumpDetail(
  WidgetTester tester,
  VacationRefundStaffState state, {
  AuthSession? session,
  VacationRefundStaffController? controller,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        vacationRefundStaffControllerProvider.overrideWith(
          () => controller ?? _SeededVacationRefundStaffController(state),
        ),
        sessionControllerProvider.overrideWith(
          () => _SeededSessionController(session ?? _managerSession),
        ),
        vacationRefundRepositoryProvider.overrideWithValue(
          VacationRefundRepository(
            api: ApiClient(
              client: MockClient((_) async => http.Response('Not Found', 404)),
              baseUrl: 'https://api.example.test',
            ),
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: const StaffVacationRefundDetailScreen(requestId: 'req-1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inspectionSection({bool skipOffstage = true}) =>
    find.byKey(
      const ValueKey('staff-vacation-inspection'),
      skipOffstage: skipOffstage,
    );

/// The inspection section sits below the request card in a tall ListView, so
/// it starts offstage in tests; scrolling it into view also exercises
/// narrow-width layout without overflow.
Future<void> _scrollToInspection(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    _inspectionSection(skipOffstage: false),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('staff vacation inspection (read-only)', () {
    testWidgets('shows subscription reference and frozen calculation', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        VacationRefundStaffState(selectedStaffRequest: _request()),
      );
      await _scrollToInspection(tester);

      final section = _inspectionSection();
      expect(section, findsOneWidget);
      expect(
        find.descendant(
          of: section,
          matching: find.text('Subscription reference & frozen calculation'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.text('Read-only · from this authorized request'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: section, matching: find.text('sub-abc-123')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.text('Bengaluru Dairy (BR-07)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.textContaining('Per-delivery share (frozen)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.textContaining('Refund total (frozen)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.textContaining('Payable snapshot (frozen)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.textContaining('Total entitlement snapshot'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('missing subscription reference renders safely', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        VacationRefundStaffState(
          selectedStaffRequest: _request(subscriptionPublicId: '   '),
        ),
      );
      await _scrollToInspection(tester);

      final section = _inspectionSection();
      expect(section, findsOneWidget);
      expect(
        find.descendant(
          of: section,
          matching: find.text('Not available'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('inspection section exposes no mutation actions', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        VacationRefundStaffState(
          selectedStaffRequest: _request(status: 'Pending'),
        ),
      );
      await _scrollToInspection(tester);

      final section = _inspectionSection();
      expect(section, findsOneWidget);
      expect(
        find.descendant(of: section, matching: find.byType(FilledButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: section, matching: find.byType(OutlinedButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: section, matching: find.byType(ElevatedButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: section, matching: find.byType(TextButton)),
        findsNothing,
      );
      // No navigation affordance inside the read-only section: the only
      // tappable is the copy-reference IconButton (framework IconButton
      // and Tooltip own internal gesture/ink widgets for the ripple and
      // long-press, so assert on button types instead of internals).
      expect(
        find.descendant(of: section, matching: find.byType(IconButton)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: section,
          matching: find.byTooltip('Copy'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('read-only role still sees inspection without decisions', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        VacationRefundStaffState(
          selectedStaffRequest: _request(status: 'Pending'),
        ),
        session: _readOnlySession,
      );
      await _scrollToInspection(tester);

      expect(_inspectionSection(), findsOneWidget);
      expect(find.text('sub-abc-123'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Approve'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Reject'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Complete'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pending approve/reject actions still work', (tester) async {
      final controller = _RecordingVacationRefundStaffController(
        VacationRefundStaffState(
          selectedStaffRequest: _request(status: 'Pending'),
        ),
      );
      await _pumpDetail(tester, controller.seed, controller: controller);
      await _scrollToInspection(tester);

      expect(_inspectionSection(), findsOneWidget);
      // Scroll back up: decision actions live in the bottom action bar.
      await tester.scrollUntilVisible(
        find.widgetWithText(OutlinedButton, 'Reject'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Reject'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Verified against frozen snapshot',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();

      expect(controller.decisions, ['reject:req-1']);
    });

    testWidgets('branch-scoped request body stays server-scoped', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        VacationRefundStaffState(
          selectedStaffRequest: _request(status: 'Approved'),
        ),
      );
      await _scrollToInspection(tester);

      // Inspection reuses the branch-scoped payload only; no branch picker
      // or subscription navigation is introduced in the section.
      expect(_inspectionSection(), findsOneWidget);
      expect(
        find.descendant(
          of: _inspectionSection(),
          matching: find.text('Bengaluru Dairy (BR-07)'),
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Complete'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Approve'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

class _SeededSessionController extends SessionController {
  _SeededSessionController(this.session);

  final AuthSession session;

  @override
  SessionState build() => SessionState.authenticated(session);
}

class _SeededVacationRefundStaffController
    extends VacationRefundStaffController {
  _SeededVacationRefundStaffController(this.seed);

  final VacationRefundStaffState seed;

  @override
  VacationRefundStaffState build() => seed;
}

class _RecordingVacationRefundStaffController
    extends VacationRefundStaffController {
  _RecordingVacationRefundStaffController(this.seed);

  final VacationRefundStaffState seed;
  final decisions = <String>[];

  @override
  VacationRefundStaffState build() => seed;

  @override
  Future<bool> reject(String requestId, {String? remarks}) async {
    decisions.add('reject:$requestId');
    return true;
  }
}
