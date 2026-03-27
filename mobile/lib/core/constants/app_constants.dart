class AppConstants {
  AppConstants._();

  // Change to your backend URL
  static const String apiBaseUrl = 'http://localhost:8000';

  // MapLibre style — use a free style or self-hosted
  // OpenFreeMap is free and open: https://openfreemap.org
  static const String mapStyleUrl =
      'https://tiles.openfreemap.org/styles/liberty';

  // H3 resolution used for tile rendering on map
  static const int h3Resolution = 9;

  // How often the app polls for capturable tiles (seconds)
  static const int capturableTilesPollIntervalSeconds = 10;

  // How often location is sent to backend (seconds)
  static const int locationBatchIntervalSeconds = 15;

  // Max points per location batch
  static const int locationBatchMaxSize = 30;

  // Minimum speed (m/s) to consider "moving" for UI purposes
  static const double movingSpeedThresholdMs = 0.5;
}
