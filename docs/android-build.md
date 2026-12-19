# Android build guide

Capacitor is configured for package ID `co.ke.sokolink`. Live credentials,
camera/location permissions and push notifications must be reviewed before
Android release.

## Build and sync

```powershell
npm.cmd install
npm.cmd run build
npx.cmd cap add android
npx.cmd cap sync android
npx.cmd cap open android
```

Run `npx.cmd cap add android` only once for a new checkout. If the Android
project already exists, start with `npm.cmd run build && npx.cmd cap sync android`.

## Android Studio

1. Open the generated `android` project.
2. Verify `co.ke.sokolink` and the application name.
3. Test on an emulator and a physical device.
4. Add signing credentials locally and never commit keystores or passwords.
5. Generate a debug APK for controlled testing.
6. Generate a signed release APK or Android App Bundle after production review.

## Current environment status

The Android project and Gradle wrapper have been generated and synced. The
debug APK build cannot run until a JDK 17+ and Android SDK are installed and
`JAVA_HOME`, `ANDROID_HOME`, and `ANDROID_SDK_ROOT` are configured.

The build attempted with `gradlew.bat assembleDebug` stopped with:
`JAVA_HOME is not set and no 'java' command could be found in your PATH`.

## Permissions

Camera and photo access are justified for profile and product images.
Foreground location is justified for delivery address and pickup/delivery
operations. Background location must not be requested unless a documented
live-tracking mode requires it. Notification permission is for delivery,
payment and support updates. All sensitive permissions require runtime consent
and clear in-app explanations.

## Firebase and deep links

Configure Firebase Cloud Messaging only when the delivery notification backend
exists. Configure Android deep links and Supabase Auth redirect URLs with the
approved HTTPS domain. Do not place server credentials or Supabase service-role
keys in the Android project.
