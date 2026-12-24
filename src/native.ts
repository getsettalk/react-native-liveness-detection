// Web and other platforms: there is no camera screen. Nothing here crashes,
// so shared code can import the package everywhere.
import { LivenessError } from './errors';
import type { CompleteOptions } from './options';
import type {
  CameraPermission,
  LivenessPhoto,
  LivenessProgress,
} from './types';

export const nativeIsAvailable = (): boolean => false;

export const nativeGetPermission = (): CameraPermission => 'blocked';

export const nativeRequestPermission = (): Promise<CameraPermission> =>
  Promise.resolve('blocked');

export const nativePrepare = (): Promise<boolean> => Promise.resolve(false);

export const nativeStart = (
  _options: CompleteOptions
): Promise<{ photos: LivenessPhoto[]; durationMs: number }> =>
  Promise.reject(new LivenessError('unsupported'));

export const nativeCancel = (): void => {};

export const nativeClearPhotos = (): Promise<void> => Promise.resolve();

export const nativeOnProgress =
  (_listener: (progress: LivenessProgress) => void): (() => void) =>
  () => {};
