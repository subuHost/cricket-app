# Cricket App

A local cricket app for Maharashtra: ball-by-ball scoring, tournaments, player stats, and YouTube live streaming with a live score bar.

The full version 1 spec is in the project's Claude Doc ("Local cricket app: version 1 feature spec").

## Current status: step 1, the streaming test

This first version only proves the hardest part works: the phone streams its camera to YouTube with a score bar drawn on the video. Tap the test buttons (0, 1, 2, 3, 4, 6, W, Wd) and the score bar on the stream updates.

| Step | What it adds | Status |
| --- | --- | --- |
| 1 | Phone streams to YouTube with a score bar | In testing |
| 2 | Sign-in, player profiles, teams | Not started |
| 3 | Match setup and ball-by-ball scoring, offline | Not started |
| 4 | Match code, live scorecard link, WhatsApp share | Not started |
| 5 | Live YouTube stream fed by the scorer's phone | Not started |
| 6 | Tournaments, points table, player stats | Not started |
| 7 | Hindi, ads, sponsor banners, polish | Not started |
| 8 | Play Store closed test and launch | Not started |

## Run it on your phone (Windows)

1. Make sure `flutter doctor` shows no red items for Flutter and Android.
2. Clone this repo and open a terminal in the folder:
   ```
   git clone https://github.com/subuHost/cricket-app.git
   cd cricket-app
   flutter pub get
   ```
3. Connect your Android phone with USB debugging on, and check `flutter devices` lists it.
4. Run:
   ```
   flutter run
   ```
   The first build takes several minutes. Gradle may download Android SDK platform 37, which the streaming library needs.

## Test the stream

1. In [YouTube Studio](https://studio.youtube.com), click **Create > Go live**, choose **Stream**, and copy the **Stream key**. Your channel must be verified for live streaming first.
2. In the app, tap the settings icon (top right), paste the stream key, and tap **Save**.
3. Point the phone at something, tap **Go live**, and watch YouTube Studio. The video appears after 10 to 20 seconds.
4. Tap the scoring buttons on the right. The score bar on YouTube should change a few seconds later.
5. Tap **Stop** when done.

Things to report back: does the video appear, does the score bar update, how long the delay is, and whether the phone gets hot or the video stutters on mobile data.

## Tech

- Flutter (Android first)
- [haishin_kit](https://pub.dev/packages/haishin_kit) for RTMP streaming and drawing the score bar onto the video
- Firebase (from step 2) for sign-in, the database and live updates

## Project layout

```
lib/
  main.dart                       App start, landscape only
  scoring/test_score.dart         Temporary test score for step 1
  streaming/stream_page.dart      Camera, Go live button, test scoring buttons
  streaming/score_bar_renderer.dart  Draws the score bar image
  streaming/settings_page.dart    Stream key screen
  streaming/stream_settings.dart  Saves the stream key on the phone
```
