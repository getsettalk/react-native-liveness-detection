<h1 align="center">react-native-liveness-detection</h1>

<p align="center">
  <b>Face liveness detection for React Native, on Android and iOS</b><br />
  Guided selfie check with blink, smile and head turns · 100% on the device · no cloud, no API key, no fees<br />
  TurboModule · New Architecture · TypeScript · Expo dev builds
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/demo.gif" alt="A whole liveness check: look straight, close your eyes, smile, turn left, turn right" width="230" />
  <br />
  <sub>A whole check on Android. The face in all pictures here is drawn by a computer.</sub>
</p>

<p align="center">
  <a href="#-installation">Installation</a> •
  <a href="#-quick-start">Quick start</a> •
  <a href="#-what-the-person-sees">What the person sees</a> •
  <a href="#-what-you-get-back">What you get back</a> •
  <a href="#-make-it-yours">Make it yours</a> •
  <a href="#-api">API</a> •
  <a href="#-making-it-stronger">Security</a> •
  <a href="#-troubleshooting">Troubleshooting</a>
</p>

**react-native-liveness-detection** opens a full-screen front camera, asks the person to do a few things (look straight, blink, smile, turn the head), and gives you one photo per step, taken in the very moment the step was seen. Use it to check that a real person is in front of the phone: profile verification, dating and social apps, KYC onboarding, exams, attendance.

| | Android | iOS |
| --- | --- | --- |
| Camera | CameraX | AVFoundation |
| Face detection | Google ML Kit | Apple Vision (part of iOS) |
| Extra download | Detector comes through Google Play services, once per phone (or [bundle it](#-android-bundle-the-face-detector)) | None |
| Minimum version | Android 7.0 (API 24) | iOS 15.1 |

> [!IMPORTANT]
> **What it can and cannot do.** The check stops simple tricks: a printed photo, a still picture, someone else's selfie from the gallery. It is **not** certified (ISO/IEC 30107-3) and does not claim to stop masks, deepfakes, a good replayed video or a modified app. It does not compare faces or recognise who someone is. For high-risk uses such as banking, have people or a certified service look at the photos too. See [Making it stronger](#-making-it-stronger).

> [!NOTE]
> **Early version.** So far it was tested on the Android emulator and the iOS Simulator with a drawn face, not yet on a real iPhone. Try it on your own phones before you release, and please [report](https://github.com/getsettalk/react-native-liveness-detection/issues) what you find.

## ✨ Features

- **Guided and automatic.** Clear instructions, live hints (“come a little closer”, “too dark”), no shutter button.
- **Nobody gets stuck.** After 15 seconds a button takes the photo anyway and marks it `detected: false`. You can turn that off.
- **A still picture doesn't pass.** An action only counts after a neutral face was seen first.
- **Private.** Nothing leaves the phone. You decide whether to upload the photos, and one call deletes them.
- **7 languages built in** (English, Hindi, German, Spanish, French, Italian, Portuguese), and every text can be replaced.
- **Your colours**, including dark themes.
- **Works in the iOS Simulator** with a placeholder picture, so you can build the rest of your flow.

## 📦 Installation

```sh
npm install react-native-liveness-detection
```

```sh
yarn add react-native-liveness-detection
```

**iOS:** say why you need the camera in `ios/<YourApp>/Info.plist`, then install the pods.

```xml
<key>NSCameraUsageDescription</key>
<string>The camera is used to check that you are a real person.</string>
```

```sh
cd ios && pod install
```

**Android:** nothing to do. The camera permission and the screen are added to your manifest by themselves.

**Expo:** works in [development builds](https://docs.expo.dev/develop/development-builds/introduction/) and with `npx expo prebuild`, not in Expo Go. Set the camera text in `app.json`:

```json
{
  "expo": {
    "ios": {
      "infoPlist": {
        "NSCameraUsageDescription": "The camera is used to check that you are a real person."
      }
    }
  }
}
```

> [!NOTE]
> This package needs the New Architecture (React Native 0.76 or newer) and contains native code: rebuild the app after installing it.

## 🚀 Quick start

```tsx
import {
  isLivenessError,
  startLivenessDetection,
} from 'react-native-liveness-detection';

async function verify() {
  try {
    const { photos, allDetected } = await startLivenessDetection({
      steps: ['front', 'blink', 'turn_left'],
    });
    console.log(allDetected, photos[0].uri); // file:///…/front.jpg
  } catch (error) {
    if (isLivenessError(error) && error.code === 'cancelled') return;
    throw error;
  }
}
```

It asks for the camera permission by itself.

### With the hook

```tsx
import { Button, Linking, Text } from 'react-native';
import { useLivenessDetection } from 'react-native-liveness-detection';

function VerifyButton() {
  const { status, result, error, start } = useLivenessDetection();

  if (error?.code === 'permission_blocked') {
    return <Button title="Allow the camera" onPress={() => Linking.openSettings()} />;
  }
  if (status === 'success') {
    return <Text>{result?.allDetected ? 'Done!' : 'We will take a look.'}</Text>;
  }
  return <Button title="Start verification" onPress={() => start()} />;
}
```

### Upload the photos, then delete them

```tsx
const { photos } = await startLivenessDetection({ steps });

const form = new FormData();
for (const photo of photos) {
  form.append(`photos[${photo.step}]`, {
    uri: photo.uri,
    name: `${photo.step}.jpg`,
    type: 'image/jpeg',
  } as any);
  form.append(`detected[${photo.step}]`, photo.detected ? '1' : '0');
}
await fetch('https://example.com/verify', { method: 'POST', body: form });
await clearPhotos();
```

## 👀 What the person sees

One instruction at a time. The ring turns green step by step, and the photo is taken by itself.

<table>
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/step-front.jpg" alt="Look straight at the camera" width="160" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/step-blink.jpg" alt="Close your eyes for a second" width="160" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/step-smile.jpg" alt="Now smile" width="160" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/step-turn-left.jpg" alt="Turn your head to your left" width="160" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/step-turn-right.jpg" alt="Turn your head to your right" width="160" /></td>
  </tr>
  <tr>
    <td align="center"><code>front</code></td>
    <td align="center"><code>blink</code></td>
    <td align="center"><code>smile</code></td>
    <td align="center"><code>turn_left</code></td>
    <td align="center"><code>turn_right</code></td>
  </tr>
</table>

When something is wrong, a hint says what to do. If a step still doesn't work after 15 seconds, a button offers to take the photo anyway:

<table>
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/hint.jpg" alt="Hint: the other side" width="200" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/manual-button.jpg" alt="Button: Not working? Take the photo" width="200" /></td>
  </tr>
  <tr>
    <td align="center">Turned the wrong way: “The other side”</td>
    <td align="center">The manual button (<code>manualCaptureAfter</code>)</td>
  </tr>
</table>

The hints are: no face, more than one person, too dark, come closer, move back, move to the middle, look straight ahead first, the other side, and hold still.

It is the same screen on both platforms:

<table>
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/step-front.jpg" alt="The check on Android" width="200" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/ios-default.jpg" alt="The check on iPhone" width="200" /></td>
  </tr>
  <tr>
    <td align="center">Android</td>
    <td align="center">iPhone (simulator, counting down)</td>
  </tr>
</table>

## 📸 What you get back

One photo per step, in order. This is the [example app](example/src/App.tsx) after a check, showing `result.photos`:

<p><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/result.jpg" alt="Example app with the photos of every step" width="240" /></p>

```js
{
  photos: [
    {
      step: 'front',
      uri: 'file:///…/liveness-detection/5f0c….jpg',
      width: 960,
      height: 1280,
      size: 38912,
      detected: true, // the phone saw it happen
    },
    // … blink, smile, …
  ],
  allDetected: true,
  durationMs: 12040,
}
```

- **Show it:** `<Image source={{ uri: photo.uri }} />`.
- **Every step detected?** Check `allDetected`. If it is `false`, look at the photos where `detected` is `false`: they were taken with the manual button.
- **Keep it?** The photos are in the cache. Upload or copy them, then call `clearPhotos()`.

### Follow the check live

```tsx
useEffect(
  () =>
    addProgressListener((p) => {
      if (p.type === 'step_completed') console.log(`${p.index + 1} of ${p.total} done`);
      if (p.type === 'hint') console.log(p.step, p.hint); // e.g. "smile", "dark"
    }),
  []
);
```

## 🎨 Make it yours

### Colours

```tsx
startLivenessDetection({
  theme: {
    background: '#101418', // behind everything
    text: '#FFFFFF', // instruction and ✕
    mutedText: '#9AA4AF', // “2 / 5”
    accent: '#38BDF8', // hints, countdown, manual button
    success: '#10B981', // the part of the ring that is done
    ring: '#2A323B', // the ring around the face
  },
  language: 'hi',
});
```

<table>
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/theme-dark-android.jpg" alt="Dark theme in Hindi on Android" width="200" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/theme-dark-ios.jpg" alt="Dark theme in Hindi on iPhone" width="200" /></td>
  </tr>
  <tr>
    <td align="center">Android</td>
    <td align="center">iPhone</td>
  </tr>
</table>

Leave out what you don't want to change. To follow the phone's dark mode, pick the theme with `useColorScheme()`. A light background is better in the dark, because it lights up the face.

### Your own words

```tsx
startLivenessDetection({
  steps: ['front', 'turn_left'],
  texts: {
    step_front: 'Hello! Look at me',
    step_turn_left: 'Show us your right ear',
    good: 'Perfect!',
  },
  theme: {
    background: '#FFF7ED',
    text: '#7C2D12',
    accent: '#EA580C',
    success: '#F59E0B',
    ring: '#FED7AA',
  },
  showStepCounter: false,
});
```

<table>
  <tr>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/theme-custom-android.jpg" alt="Orange theme with own texts on Android" width="200" /></td>
    <td align="center"><img src="https://raw.githubusercontent.com/getsettalk/react-native-liveness-detection/main/docs/images/theme-custom-ios.jpg" alt="Orange theme with own texts on iPhone" width="200" /></td>
  </tr>
  <tr>
    <td align="center">Android</td>
    <td align="center">iPhone</td>
  </tr>
</table>

All texts and their English defaults:

| Key | Default |
| --- | --- |
| `step_front` | Look straight at the camera |
| `step_blink` | Close your eyes for a second |
| `step_smile` | Now smile |
| `step_turn_left` | Turn your head to your left |
| `step_turn_right` | Turn your head to your right |
| `hint_no_face` | Put your face inside the shape |
| `hint_one_face` | Only one person, please |
| `hint_dark` | It’s too dark. Find more light. |
| `hint_closer` | Come a little closer |
| `hint_farther` | Move back a little |
| `hint_center` | Move your face to the middle |
| `hint_hold` | Hold still… |
| `hint_look_ahead` | Look straight ahead first |
| `hint_other_side` | The other side |
| `good` | Good! |
| `loading` | Getting ready… |
| `take_anyway` | Not working? Take the photo |
| `close` | Close |

### Another language

`en`, `hi`, `de`, `es`, `fr`, `it` and `pt` are built in: `language: 'es'`. For any other, pass the texts, for example from i18next:

```tsx
const texts = Object.fromEntries(
  Object.keys(getDefaultTexts()).map((key) => [key, t(`liveness.${key}`)])
);
startLivenessDetection({ texts });
```

### Which steps, and how strict

```tsx
// Quick and easy: one photo, straight ahead.
startLivenessDetection({ steps: ['front'] });

// Strict: only photos where the step was really seen, and a bigger turn.
startLivenessDetection({
  steps: stepsFromYourServer,
  manualCaptureAfter: false,
  turnAngle: 35,
});

// Friendly: offer the manual button early, and make small photos.
startLivenessDetection({ manualCaptureAfter: 8000, maxPhotoSize: 800, photoQuality: 0.8 });
```

## 📖 API

### `startLivenessDetection(options?): Promise<LivenessResult>`

Opens the camera screen. Rejects with a [`LivenessError`](#errors).

| Option | Type | Default | |
| --- | --- | --- | --- |
| `steps` | `LivenessStep[]` | `front` + 2 random | `'front'`, `'blink'`, `'smile'`, `'turn_left'`, `'turn_right'`. `front` always comes first and is added if missing. Left and right are the person's own. |
| `language` | `'en' \| 'hi' \| 'de' \| 'es' \| 'fr' \| 'it' \| 'pt'` | `'en'` | Built-in texts. |
| `texts` | `Partial<LivenessTexts>` | | Replaces some or all texts. |
| `theme` | `Partial<LivenessTheme>` | light | `background`, `text`, `mutedText`, `accent`, `success`, `ring`. A light background also lights up the face. |
| `manualCaptureAfter` | `number \| false` | `15000` | Milliseconds until the “take the photo” button appears. `false`: never, every photo must be detected. |
| `turnAngle` | `number` | `25` | Degrees the head has to turn (15–45). |
| `maxPhotoSize` | `number` | `1280` | Longest side in pixels (320–1920). |
| `photoQuality` | `number` | `0.88` | JPEG quality (0.1–1). |
| `brightScreen` | `boolean` | `true` | Full brightness while the camera is open. |
| `haptics` | `boolean` | `true` | Vibrate after each step. |
| `showStepCounter` | `boolean` | `true` | “2 / 4” at the top. |
| `requestPermission` | `boolean` | `true` | Ask for the camera first if needed. |

```ts
interface LivenessResult {
  photos: {
    step: LivenessStep;
    uri: string; // file://…, JPEG
    width: number;
    height: number;
    size: number; // bytes
    detected: boolean; // false: taken with the manual button
  }[];
  allDetected: boolean;
  durationMs: number;
}
```

### Other functions

| | |
| --- | --- |
| `useLivenessDetection()` | `{ status, result, error, start, reset }`. `start()` never rejects. |
| `isAvailable()` | Whether there is a front camera (sync). |
| `prepare()` | Gets the face detector ready ahead of time. `true`: ready now, `false`: still downloading or not available. Call it when the app starts or before you show your “verify” button. |
| `getCameraPermission()` | `'granted'`, `'denied'`, `'blocked'` or `'undetermined'` (sync). Android can't tell `blocked` from `denied` before asking. |
| `requestCameraPermission()` | Asks, and resolves with the same values. |
| `cancel()` | Closes the screen; the running check rejects with `cancelled`. |
| `clearPhotos()` | Deletes the photos from the phone. Starting a new check does that too. |
| `addProgressListener(fn)` | `step_started`, `step_completed` and `hint` events while the check runs. Returns a function that stops it. |
| `createRandomSteps(count?, actions?)` | `front` and `count` different random actions. |
| `getDefaultTexts(language?)` | The built-in texts, as a starting point for your own. |

### Errors

Everything rejects with a `LivenessError`. Look at `error.code`:

| Code | Meaning |
| --- | --- |
| `cancelled` | The person closed the screen, or you called `cancel()`. |
| `permission_denied` | No camera permission; you may ask again. |
| `permission_blocked` | Refused for good. Send the person to `Linking.openSettings()`. |
| `no_camera` | No front camera. |
| `camera_error` | The camera didn't open or stopped. |
| `detector_unavailable` | Android: no face detector on this phone, and `manualCaptureAfter` is `false`. |
| `busy` | A check is already open. |
| `invalid_options` | See `error.message`. |
| `missing_usage_description` | iOS: `NSCameraUsageDescription` is missing. |
| `unsupported` | Not Android or iOS. |

## 🤖 Android: bundle the face detector

By default Google Play services downloads the detector once per phone, which keeps your app small. To ship it inside the app instead (bigger app, works at once and without Google Play services), add this to `android/build.gradle`:

```groovy
buildscript {
  ext {
    livenessDetectionBundledModel = true
    // livenessDetectionCameraXVersion = "1.5.1"
  }
}
```

## 🛡 Making it stronger

The app runs on the person's own phone, so don't trust its answer alone.

1. **Let your server choose the steps**, at random, for every check. Then a video can't be prepared in advance.
2. **Give each check a short life**, for example 5 minutes, and accept it once.
3. **Compare the uploaded photos with the steps you asked for**, by people or on your server.
4. **Treat `detected: false` as “please look”**, not as a pass. Or use `manualCaptureAfter: false`.
5. **Add Play Integrity and App Attest** to notice modified apps.

## 🔒 Privacy

The package sends nothing anywhere and keeps the photos only in the app's cache, until you call `clearPhotos()`, start another check, or the system cleans up. On Android, Google ML Kit [may send usage metrics to Google](https://developers.google.com/ml-kit/android-data-disclosure), not pictures.

Photos of faces are sensitive data. If you upload them: tell people before the check, say so in your privacy policy, fill in the Google Play Data safety form and the App Store privacy details, and delete the photos when you no longer need them.

## ❓ Troubleshooting

- **`TurboModuleRegistry.getEnforcing(...): 'LivenessDetection' could not be found`:** rebuild the app after installing (and run `pod install`). Expo Go doesn't work.
- **iOS shows a grey picture that says “Simulator”:** the simulator has no camera. Photos there are always `detected: false`. Use a real iPhone.
- **Android stays on “Getting ready…”:** the detector is still downloading. Call `prepare()` earlier or [bundle it](#-android-bundle-the-face-detector).

## 🧪 Try the example

```sh
git clone https://github.com/getsettalk/react-native-liveness-detection.git
cd react-native-liveness-detection
yarn
yarn example android # or: (cd example/ios && pod install) && yarn example ios
```

## 🤝 Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Tests: `yarn test` (JavaScript), `yarn test:ios` (iOS step rules, needs a Mac), and `./gradlew :react-native-liveness-detection:testDebugUnitTest` in `example/android`.

## 📄 License

[MIT](LICENSE) © Sujeet Kumar
