import { LivenessError, toLivenessError } from './errors';
import {
  nativeCancel,
  nativeClearPhotos,
  nativeGetPermission,
  nativeIsAvailable,
  nativeOnProgress,
  nativePrepare,
  nativeRequestPermission,
  nativeStart,
} from './native';
import { completeOptions } from './options';
import { TEXTS } from './texts';
import type {
  CameraPermission,
  LivenessLanguage,
  LivenessOptions,
  LivenessProgress,
  LivenessResult,
  LivenessTexts,
} from './types';

/** Whether this device can do a check (it has a front camera). */
export const isAvailable = (): boolean => nativeIsAvailable();

/** The camera permission right now. Never shows a question. */
export const getCameraPermission = (): CameraPermission =>
  nativeGetPermission();

/** Asks for the camera, if the system still allows asking. */
export const requestCameraPermission = (): Promise<CameraPermission> =>
  nativeRequestPermission();

/**
 * Gets the face detector ready ahead of time. On Android, Google Play services
 * downloads it once per phone; on iOS it is part of the system.
 *
 * `true`: ready now. `false`: still downloading, or not available.
 */
export const prepare = (): Promise<boolean> => nativePrepare();

const ensurePermission = async (options: LivenessOptions): Promise<void> => {
  let permission = nativeGetPermission();
  if (
    options.requestPermission !== false &&
    (permission === 'denied' || permission === 'undetermined')
  ) {
    permission = await nativeRequestPermission();
  }
  if (permission !== 'granted') {
    throw new LivenessError(
      permission === 'blocked' ? 'permission_blocked' : 'permission_denied'
    );
  }
};

/**
 * Opens the camera screen, guides the person through the steps and resolves
 * with one photo per step. Rejects with a {@link LivenessError}.
 */
export const startLivenessDetection = async (
  options: LivenessOptions = {}
): Promise<LivenessResult> => {
  const complete = completeOptions(options);
  try {
    // Without a camera there is nothing to ask for: native says what is wrong.
    if (nativeIsAvailable()) await ensurePermission(options);
    const { photos, durationMs } = await nativeStart(complete);
    return {
      photos,
      allDetected: photos.every((photo) => photo.detected),
      durationMs,
    };
  } catch (error) {
    throw toLivenessError(error);
  }
};

/** Closes the camera screen. The running check rejects with `cancelled`. */
export const cancel = (): void => nativeCancel();

/**
 * Deletes the photos from the phone. Call it once they are uploaded or no
 * longer needed. Starting a new check deletes the old photos too.
 */
export const clearPhotos = (): Promise<void> => nativeClearPhotos();

/** Follow the check live, e.g. for analytics. Returns a function that stops it. */
export const addProgressListener = (
  listener: (progress: LivenessProgress) => void
): (() => void) => nativeOnProgress(listener);

/** The built-in texts, e.g. as a starting point for another language. */
export const getDefaultTexts = (
  language: LivenessLanguage = 'en'
): LivenessTexts => ({ ...TEXTS[language] });
