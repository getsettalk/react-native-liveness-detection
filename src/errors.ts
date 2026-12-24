import type { LivenessErrorCode } from './types';

const CODES: readonly string[] = [
  'cancelled',
  'permission_denied',
  'permission_blocked',
  'no_camera',
  'camera_error',
  'detector_unavailable',
  'busy',
  'invalid_options',
  'missing_usage_description',
  'unsupported',
] satisfies LivenessErrorCode[];

/** Everything this package throws. Look at `code`, not at `message`. */
export class LivenessError extends Error {
  readonly code: LivenessErrorCode;

  constructor(code: LivenessErrorCode, message?: string) {
    super(message ?? code);
    this.name = 'LivenessError';
    this.code = code;
  }
}

export const isLivenessError = (error: unknown): error is LivenessError =>
  error instanceof LivenessError;

/** Turns whatever native rejected with into a LivenessError. */
export const toLivenessError = (error: unknown): LivenessError => {
  if (isLivenessError(error)) return error;
  const { code, message } = (error ?? {}) as {
    code?: unknown;
    message?: unknown;
  };
  return new LivenessError(
    typeof code === 'string' && CODES.includes(code)
      ? (code as LivenessErrorCode)
      : 'unknown',
    typeof message === 'string' ? message : String(error)
  );
};
