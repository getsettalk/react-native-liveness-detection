/** What the person is asked to do in front of the camera. */
export type LivenessStep =
  'front' | 'blink' | 'smile' | 'turn_left' | 'turn_right';

/** Any step except `front`, which always comes first. */
export type LivenessAction = Exclude<LivenessStep, 'front'>;

/** Languages with built-in texts. Use `texts` for any other language. */
export type LivenessLanguage = 'en' | 'hi' | 'de' | 'es' | 'fr' | 'it' | 'pt';

/** Everything the camera screen can say. */
export interface LivenessTexts {
  step_front: string;
  step_blink: string;
  step_smile: string;
  step_turn_left: string;
  step_turn_right: string;
  hint_no_face: string;
  hint_one_face: string;
  hint_dark: string;
  hint_closer: string;
  hint_farther: string;
  hint_center: string;
  hint_hold: string;
  hint_look_ahead: string;
  hint_other_side: string;
  /** Shown for a moment after each step. */
  good: string;
  /** While the camera opens, or the face detector is still downloading (Android). */
  loading: string;
  /** The button that takes the photo without detection. */
  take_anyway: string;
  /** Read out by screen readers for the ✕ button. */
  close: string;
}

/** Colours of the camera screen: hex, `rgb()`, `hsl()` or a named colour. */
export interface LivenessTheme {
  /** Behind everything. Keep it light: it lights up the face. Default `#FFFFFF`. */
  background: string;
  /** The instruction. Default `#1B1429`. */
  text: string;
  /** The step counter. Default `#6B6480`. */
  mutedText: string;
  /** Hints and the manual button. Default `#7C3AED`. */
  accent: string;
  /** The ring for finished steps. Default `#10B981`. */
  success: string;
  /** The ring around the face. Default `#E5E1EE`. */
  ring: string;
}

export interface LivenessOptions {
  /**
   * What to ask for, in this order. `front` is put first if it is missing.
   * Best chosen at random by your server for every check.
   * Default: `front` and 2 random actions.
   */
  steps?: readonly LivenessStep[];
  /** Built-in texts to use. Default `en`. */
  language?: LivenessLanguage;
  /** Replaces some or all texts. */
  texts?: Partial<LivenessTexts>;
  theme?: Partial<LivenessTheme>;
  /**
   * After this many milliseconds on one step, offer a button that takes the
   * photo without detection (`detected: false`). `false` never offers it.
   * Default `15000`.
   */
  manualCaptureAfter?: number | false;
  /** How far the head has to turn, in degrees (15–45). Default `25`. */
  turnAngle?: number;
  /** Longest side of a photo, in pixels (320–1920). Default `1280`. */
  maxPhotoSize?: number;
  /** JPEG quality, 0.1–1. Default `0.88`. */
  photoQuality?: number;
  /** Turn the screen to full brightness while the camera is open. Default `true`. */
  brightScreen?: boolean;
  /** Vibrate after each step. Default `true`. */
  haptics?: boolean;
  /** Show “2 / 4” at the top. Default `true`. */
  showStepCounter?: boolean;
  /** Ask for the camera permission first if needed. Default `true`. */
  requestPermission?: boolean;
}

export interface LivenessPhoto {
  step: LivenessStep;
  /** `file://` address in the app's cache. */
  uri: string;
  width: number;
  height: number;
  /** Bytes. */
  size: number;
  /**
   * `true`: the phone saw the person do the step, and this is that very frame.
   * `false`: taken with the manual button.
   */
  detected: boolean;
}

export interface LivenessResult {
  /** One photo per step, in order. */
  photos: LivenessPhoto[];
  /** Whether every step was detected. */
  allDetected: boolean;
  /** From opening the camera to the last photo, in milliseconds. */
  durationMs: number;
}

export type LivenessHint =
  | 'no_face'
  | 'one_face'
  | 'dark'
  | 'closer'
  | 'farther'
  | 'center'
  | 'hold'
  | 'look_ahead'
  | 'other_side';

export type LivenessProgress =
  | {
      type: 'step_started' | 'step_completed';
      step: LivenessStep;
      /** Starts at 0. */
      index: number;
      total: number;
    }
  | {
      type: 'hint';
      step: LivenessStep;
      index: number;
      total: number;
      hint: LivenessHint;
    };

export type CameraPermission =
  | 'granted'
  /** Not allowed, but the system may show its question (again). */
  | 'denied'
  /** Refused for good: only the phone's settings can change it. */
  | 'blocked'
  /** iOS: never asked yet. */
  | 'undetermined';

export type LivenessErrorCode =
  /** The person closed the screen, or `cancel()` was called. */
  | 'cancelled'
  | 'permission_denied'
  | 'permission_blocked'
  /** No front camera. */
  | 'no_camera'
  /** The camera didn't open or stopped working. */
  | 'camera_error'
  /** No face detector on this phone and `manualCaptureAfter` is `false`. */
  | 'detector_unavailable'
  /** A check is already open. */
  | 'busy'
  | 'invalid_options'
  /** iOS: `NSCameraUsageDescription` is missing from Info.plist. */
  | 'missing_usage_description'
  /** Not Android or iOS. */
  | 'unsupported'
  | 'unknown';
