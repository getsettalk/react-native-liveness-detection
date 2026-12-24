import { useCallback, useEffect, useRef, useState } from 'react';
import { toLivenessError, type LivenessError } from './errors';
import { startLivenessDetection } from './liveness';
import type { LivenessOptions, LivenessResult } from './types';

export type LivenessStatus =
  'idle' | 'running' | 'success' | 'cancelled' | 'error';

export interface UseLivenessDetection {
  status: LivenessStatus;
  /** Set when `status` is `success`. */
  result: LivenessResult | null;
  /** Set when `status` is `error`. */
  error: LivenessError | null;
  /** Never rejects: resolves with the result, or `null` if there is none. */
  start(options?: LivenessOptions): Promise<LivenessResult | null>;
  /** Back to `idle`. */
  reset(): void;
}

interface State {
  status: LivenessStatus;
  result: LivenessResult | null;
  error: LivenessError | null;
}

const IDLE: State = { status: 'idle', result: null, error: null };

/** `startLivenessDetection` as React state. */
export const useLivenessDetection = (): UseLivenessDetection => {
  const [state, setState] = useState<State>(IDLE);
  const mounted = useRef(true);
  const running = useRef(false);

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  const start = useCallback(async (options?: LivenessOptions) => {
    // A double tap on the button must not turn into a "busy" error.
    if (running.current) return null;
    running.current = true;
    const show = (next: State) => {
      if (mounted.current) setState(next);
    };
    show({ ...IDLE, status: 'running' });
    try {
      const result = await startLivenessDetection(options);
      show({ status: 'success', result, error: null });
      return result;
    } catch (cause) {
      const error = toLivenessError(cause);
      show(
        error.code === 'cancelled'
          ? { ...IDLE, status: 'cancelled' }
          : { status: 'error', result: null, error }
      );
      return null;
    } finally {
      running.current = false;
    }
  }, []);

  const reset = useCallback(() => setState(IDLE), []);

  return { ...state, start, reset };
};
