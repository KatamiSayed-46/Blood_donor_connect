import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'i18n.dart';
import 'widgets.dart';

/// Current position with permission handling; shows a toast and returns null on failure.
Future<Position?> currentPosition(BuildContext context) async {
  String? problem;
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      problem = 'location.serviceOff';
    } else {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        problem = 'location.denied';
      } else {
        return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)),
        );
      }
    }
  } catch (_) {
    problem = 'location.failed';
  }
  if (context.mounted) toast(context, context.tr(problem), error: true);
  return null;
}
