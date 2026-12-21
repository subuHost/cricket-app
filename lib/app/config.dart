/// App-wide settings you fill in once after creating the Firebase project.
/// See SETUP.md for where to find each value.
class AppConfig {
  /// Public web address of the live scorecard page (Firebase Hosting).
  /// After `firebase deploy`, it is https://local-cricket-8713d.web.app
  static const scorecardBaseUrl = 'https://local-cricket-8713d.web.app';

  /// "Web client ID" from Firebase console > Authentication > Sign-in method
  /// > Google > Web SDK configuration. Needed for Google sign-in on Android.
  static const googleServerClientId =
      '279740590805-3taodpq1qvgavhlu2nr7odg2vmuu9c5t.apps.googleusercontent.com';

  /// AdMob banner ad unit. This is Google's official TEST id; replace it with
  /// your real ad unit id before publishing.
  static const bannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';

  /// Privacy policy and account deletion pages (needed for Google Play).
  static const privacyUrl = '$scorecardBaseUrl/privacy.html';
  static const deleteAccountUrl = '$scorecardBaseUrl/delete-account.html';

  /// Link to a match's public scorecard page.
  static String scorecardUrl(String matchId) => '$scorecardBaseUrl/?m=$matchId';

  /// Public tournament page: fixtures, points table and leaderboards.
  static String tournamentUrl(String tournamentId) =>
      '$scorecardBaseUrl/tournament.html?t=$tournamentId';

  /// Link to the score overlay page for OBS / desktop streaming software.
  static String overlayUrl(String matchId) =>
      '$scorecardBaseUrl/overlay.html?m=$matchId';
}
