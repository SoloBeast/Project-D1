import 'package:doodh_direct_mobile/features/customer/google_map_coordinate_picker.dart';
import 'package:doodh_direct_mobile/features/customer/location_permission.dart';
import 'package:doodh_direct_mobile/features/customer/maps_script_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _GrantedLocationPermissionService implements LocationPermissionService {
  const _GrantedLocationPermissionService();

  @override
  Future<LocationGateStatus> checkStatus() async =>
      LocationGateStatus.granted;

  @override
  Future<LocationGateStatus> requestAccess() async =>
      LocationGateStatus.granted;

  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<void> openSettings() async {}
}

/// Regression test for the Android "Google Maps is available only in the
/// Flutter Web build" bug: on native platforms the loader must resolve so
/// the native GoogleMap path is used instead of surfacing a Web-only error.
void main() {
  test('native maps loader resolves without a Web-only error', () async {
    await expectLater(loadGoogleMapsScript(''), completes);
    await expectLater(loadGoogleMapsScript('any-key'), completes);
  });

  testWidgets('picker with a resolved loader never shows the Web-only message',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GoogleMapCoordinatePicker(
          onLocationSelected: (_) {},
          locationPermissionService:
              const _GrantedLocationPermissionService(),
          mapsLoader: () => loadGoogleMapsScript(''),
          mapBuilder: (_, _, _) => const Text('native map path'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('available only in the Flutter Web build'),
      findsNothing,
    );
    expect(find.text('native map path'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
