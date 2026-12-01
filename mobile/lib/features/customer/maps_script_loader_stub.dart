import 'dart:async';

/// Native-platform loader (Android/iOS/desktop/test).
///
/// Native map rendering is provided by the `google_maps_flutter` plugin
/// (Android `com.google.android.geo.API_KEY` manifest metadata / iOS
/// `GMSServices`), so there is no JavaScript to inject here. Resolve
/// immediately so the native `GoogleMap` widget can be built. The Web-only
/// JavaScript injection lives in `maps_script_loader_web.dart`.
Future<void> loadMapsScript(String apiKey) async {}

class MapsScriptLoaderException implements Exception {
  const MapsScriptLoaderException(this.message);

  final String message;

  @override
  String toString() => message;
}
