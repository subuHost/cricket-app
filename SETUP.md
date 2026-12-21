# Setup guide (Windows)

Do these steps once. They connect the app to your own Firebase project and YouTube. Allow about 1 hour.

## 1. Tools on your PC

1. Flutter 3.44 or newer and Android Studio (run `flutter doctor`, everything green for Android).
2. Android Studio > Settings > Languages & Frameworks > Android SDK > SDK Tools: tick **Android SDK Command-line Tools (latest)**, then run `flutter doctor --android-licenses`.
3. Node.js LTS from https://nodejs.org (needed for the Firebase command line).
4. In a new terminal:
   ```
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   ```
   If `flutterfire` is "not recognised", add `%LOCALAPPDATA%\Pub\Cache\bin` to your PATH and reopen the terminal.

## 2. Create the Firebase project

1. Go to https://console.firebase.google.com and click **Create a project**. Any name works, for example `local-cricket`. Google Analytics is optional.
2. **Firestore:** Build > Firestore Database > Create database. Pick location **asia-south1 (Mumbai)** and start in **production mode**.
3. **Sign-in:** Build > Authentication > Get started > Sign-in method > **Google** > Enable > Save.
   Open Google again and copy the **Web client ID** under "Web SDK configuration". Paste it into `lib/app/config.dart` as `googleServerClientId`.

## 3. Connect the app to Firebase

In the project folder:
```
flutterfire configure --project=YOUR-PROJECT-ID --platforms=android,web
```
This replaces `lib/firebase_options.dart` and adds `android/app/google-services.json`.

Google sign-in on Android also needs your PC's debug key fingerprint:
```
cd android
gradlew signingReport
```
Copy the **SHA1** of the `debug` variant. In Firebase console > Project settings > Your apps > the Android app, click **Add fingerprint** and paste it. Then download `google-services.json` again into `android/app/`. (Later, add the SHA1 of your release key and of Google Play's app signing key too.)

## 4. Security rules and the web scorecard

1. Open `hosting/config.js` and paste the values of the **web** app from Firebase console > Project settings > Your apps (the `</>` app that `flutterfire configure` created).
2. Put your project id into `.firebaserc` (replace `YOUR-PROJECT-ID`).
3. Deploy:
   ```
   firebase deploy --only firestore:rules,hosting
   ```
4. The scorecard is now at `https://YOUR-PROJECT-ID.web.app/?m=MATCH_ID`. Put `https://YOUR-PROJECT-ID.web.app` into `lib/app/config.dart` as `scorecardBaseUrl`.

Everything here fits Firebase's free Spark plan. No Cloud Functions are used.

## 5. YouTube (for "Create YouTube live automatically")

Pasting a stream key works without this step. For automatic setup:

1. Open https://console.cloud.google.com, select the same project, then **APIs & Services > Library**, search **YouTube Data API v3** and click **Enable**.
2. **APIs & Services > OAuth consent screen:** add the scope `https://www.googleapis.com/auth/youtube`. While the app is in "Testing", add the Google accounts of your organisers as **test users** (up to 100). Before a public launch, Google must verify the app for this scope.
3. Each organiser's YouTube channel must be enabled for live streaming once at https://www.youtube.com/features (phone verification; the first time can take up to 24 hours).

## 5b. Push alerts, crash reports and analytics

These came with version 1.1.

1. **Crash reports:** in the Firebase console, open **Crashlytics** and click
   **Enable**. Crashes from testers' phones show there a few minutes after
   they happen. Nothing is sent while you run the app from your laptop
   (debug mode).
2. **Analytics:** in the Firebase console, open **Analytics** and click
   **Enable Google Analytics** if it is off. Events: match created, started,
   completed, scorecard shared, stream started.
3. **Push alerts** need the **Blaze (pay as you go)** plan, because they run
   as a Cloud Function. At our size it stays inside the free allowance
   (2 million function runs a month). Set a budget alert so you are never
   surprised:
   - Firebase console > gear icon > **Usage and billing** > **Modify plan** >
     **Blaze**, add a card.
   - Google Cloud console > **Billing** > **Budgets & alerts** > create a
     budget of ₹500 a month with email alerts.
   - Then deploy the function from the project folder:
     ```
     cd functions
     npm install
     cd ..
     firebase deploy --only functions
     ```
   Without Blaze, everything else works; only the alerts are not sent.

## 6. Run it

```
flutter pub get
flutter run
```
With your phone connected by USB (USB debugging on).

## 7. Before publishing to Google Play

1. Create an AdMob account at https://admob.google.com, add the Android app and a **banner** ad unit.
   Replace the test ids: `android/app/src/main/AndroidManifest.xml` (APPLICATION_ID) and `lib/app/config.dart` (`bannerAdUnitId`).
2. Change the application id `com.localcricket.cricket_app` in `android/app/build.gradle.kts` if you want your own (do it before the first upload; it can never change later), and the app name in `AndroidManifest.xml`.
3. Create a release signing key and build: `flutter build appbundle`.
4. New personal Play Console accounts must run a **closed test with at least 12 testers for 14 days** before going to production.
