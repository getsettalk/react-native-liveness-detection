import {
  TurboModuleRegistry,
  type CodegenTypes,
  type TurboModule,
} from 'react-native';

/**
 * Codegen spec for the native module (New Architecture / TurboModule).
 * Keep this file's name and the `Native` prefix: codegen derives the
 * generated Android/iOS spec classes from it.
 */
export type NativeProgressEvent = {
  type: string;
  step: string;
  index: number;
  total: number;
  hint: string;
};

export interface Spec extends TurboModule {
  /** Whether this device has a front camera (sync). */
  isAvailable(): boolean;
  /** `granted`, `denied`, `blocked` or `undetermined` (sync). */
  getCameraPermission(): string;
  /** iOS only: Android asks through PermissionsAndroid. */
  requestCameraPermission(): Promise<string>;
  /** Resolves `true` when the face detector is ready to use. */
  prepare(): Promise<boolean>;
  /** Opens the camera screen. Always gets complete, validated options. */
  start(options: CodegenTypes.UnsafeObject): Promise<CodegenTypes.UnsafeObject>;
  /** Closes the camera screen; the pending `start` rejects with `cancelled`. */
  cancel(): void;
  /** Deletes every photo this module has taken. */
  clearPhotos(): Promise<void>;

  readonly onProgress: CodegenTypes.EventEmitter<NativeProgressEvent>;
}

export default TurboModuleRegistry.getEnforcing<Spec>('LivenessDetection');
