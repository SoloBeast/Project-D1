import 'package:doodh_direct_mobile/features/customer/google_map_coordinate_picker.dart';
import 'package:doodh_direct_mobile/features/customer/location_permission.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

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

/// Regression coverage for Android pinch-to-zoom:
/// the native GoogleMap must eagerly claim gestures inside the scrolling
/// address form and must leave all map gestures enabled.
void main() {
  testWidgets('native map enables gestures and claims them eagerly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              GoogleMapCoordinatePicker(
                onLocationSelected: (_) {},
                locationPermissionService:
                    const _GrantedLocationPermissionService(),
                mapsLoader: () async {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(map.zoomGesturesEnabled, isTrue);
    expect(map.scrollGesturesEnabled, isTrue);
    expect(map.rotateGesturesEnabled, isTrue);
    expect(map.tiltGesturesEnabled, isTrue);

    final recognizers = map.gestureRecognizers;
    expect(recognizers, isNotNull);
    final createsEager = recognizers.any(
      (Factory<OneSequenceGestureRecognizer> factory) =>
          factory.constructor() is EagerGestureRecognizer,
    );
    expect(createsEager, isTrue);
    expect(tester.takeException(), isNull);
  });
}
