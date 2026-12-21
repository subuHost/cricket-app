# Publishing to Google Play

## 1. Before the first upload

1. **App name:** change `android:label="Cricket App"` in `android/app/src/main/AndroidManifest.xml` once you choose the name.
2. **App id:** `com.localcricket.cricket_app` can never change after the first upload. Keep it, or change it now (and re-register the Android app in Firebase).
3. **Contact email:** replace `CONTACT_EMAIL` in `hosting/privacy.html` and `hosting/delete-account.html`, then `firebase deploy --only hosting`.
4. **AdMob:** create the app and a banner ad unit at https://admob.google.com and replace the test ids in `AndroidManifest.xml` (APPLICATION_ID) and `lib/app/config.dart` (`bannerAdUnitId`). Never click your own real ads.
5. **YouTube scope:** in Google Cloud > OAuth consent screen, submit the app for verification of the `youtube` scope (or keep it in Testing and add organisers as test users).

## 2. Create the upload key (once; keep it safe forever)

```
"C:\Program Files\Android\Android Studio\jbr\bin\keytool" -genkey -v -keystore "%USERPROFILE%\cricket-upload.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Create `android/key.properties` (it is git-ignored):

```
storePassword=THE_PASSWORD_YOU_CHOSE
keyPassword=THE_PASSWORD_YOU_CHOSE
keyAlias=upload
storeFile=C:\\Users\\Subodh\\cricket-upload.jks
```

Back up the `.jks` file and passwords. If you lose them you cannot update the app.

## 3. Build

```
flutter build appbundle
```

The file is `build/app/outputs/bundle/release/app-release.aab`.

## 4. Play Console

1. Create the app at https://play.google.com/console (US$25 one-time account fee).
2. Upload the `.aab` to **Testing > Closed testing**, add at least **12 testers** (their Gmail addresses) and keep them opted in for **14 days**. New personal accounts must do this before production.
3. After the upload, open **Setup > App signing**, copy the **SHA-1** of the *app signing key* and of the *upload key*, and add both in Firebase > Project settings > Your apps > Android app > Add fingerprint. Without this, Google sign-in fails in the Play Store version.
4. Fill in the store listing, content rating, data safety and the privacy policy URL below, then apply for production.

## Store listing (draft)

**Short description (80 characters max):**
Score local cricket ball by ball, run tournaments and stream live to YouTube.

**Full description:**
Cricket App is made for local cricket in your town or village.

- Ball-by-ball scoring with wides, no-balls, byes and every type of wicket. Works even without internet.
- Share a live scorecard link on WhatsApp. Anyone can follow the score without installing the app.
- Stream your match to YouTube with a live score bar on the video. One phone films, another phone scores.
- Join a match with a 6-digit code as scorer, camera or viewer.
- Run tournaments with fixtures, an automatic points table with net run rate, and top run-scorer and wicket-taker lists.
- Player profiles with career batting and bowling stats.
- Available in English and Hindi.

**Category:** Sports. **Tags:** cricket, scoring, tournament.

**Privacy policy URL:** https://local-cricket-8713d.web.app/privacy.html
**Account deletion URL:** https://local-cricket-8713d.web.app/delete-account.html

## Data safety form (answers)

| Question | Answer |
| --- | --- |
| Does the app collect or share user data? | Yes |
| Is all data encrypted in transit? | Yes (Firebase uses HTTPS) |
| Can users request deletion? | Yes (in the app and on the web page above) |
| Personal info: Name | Collected; App functionality, Account management |
| Personal info: Email address | Collected; Account management |
| Personal info: Phone number | Collected; App functionality |
| Personal info: User IDs | Collected; Account management |
| App activity: Other user-generated content (scores) | Collected; App functionality |
| Device or other IDs (advertising ID) | Collected and shared with Google AdMob; Advertising |
| Photos and videos / Audio | Not collected (the stream goes straight to YouTube) |
| Location | Not collected |

## Store graphics you need

- App icon 512 x 512 PNG
- Feature graphic 1024 x 500
- At least 2 phone screenshots (scoring screen, live scorecard, points table, streaming)
