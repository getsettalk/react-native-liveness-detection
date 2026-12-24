// Android / iOS: backed by the TurboModule.
import { PermissionsAndroid, Platform, processColor } from 'react-native';
import { LivenessError } from './errors';
import NativeLivenessDetection from './NativeLivenessDetection';
import type { CompleteOptions } from './options';
import type {
  CameraPermission,
  LivenessPhoto,
  LivenessProgress,
} from './types';

export const nativeIsAvailable = (): boolean =>
  NativeLivenessDetection.isAvailable();

export const nativeGetPermission = (): CameraPermission =>
  NativeLivenessDetection.getCameraPermission() as CameraPermission;

export const nativeRequestPermission = async (): Promise<CameraPermission> => {
  if (Platform.OS !== 'android') {
    return (await NativeLivenessDetection.requestCameraPermission()) as CameraPermission;
  }
  const { PERMISSIONS, RESULTS } = PermissionsAndroid;
  const answer = await PermissionsAndroid.request(PERMISSIONS.CAMERA);
  if (answer === RESULTS.GRANTED) return 'granted';
  return answer === RESULTS.NEVER_ASK_AGAIN ? 'blocked' : 'denied';
};

export const nativePrepare = (): Promise<boolean> =>
  NativeLivenessDetection.prepare();

export const nativeStart = async (
  options: CompleteOptions
): Promise<{ photos: LivenessPhoto[]; durationMs: number }> => {
  const theme = Object.fromEntries(
    Object.entries(options.theme).map(([name, value]) => {
      const color = processColor(value);
      if (typeof color !== 'number') {
        throw new LivenessError(
          'invalid_options',
          `theme.${name}: "${String(value)}" is not a colour`
        );
      }
      return [name, color];
    })
  );
  return (await NativeLivenessDetection.start({ ...options, theme })) as {
    photos: LivenessPhoto[];
    durationMs: number;
  };
};

export const nativeCancel = (): void => NativeLivenessDetection.cancel();

export const nativeClearPhotos = (): Promise<void> =>
  NativeLivenessDetection.clearPhotos();

export const nativeOnProgress = (
  listener: (progress: LivenessProgress) => void
): (() => void) => {
  const subscription = NativeLivenessDetection.onProgress(
    ({ type, hint, ...where }) =>
      listener(
        (type === 'hint'
          ? { type, hint, ...where }
          : { type, ...where }) as LivenessProgress
      )
  );
  return () => subscription.remove();
};
