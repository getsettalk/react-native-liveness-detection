import { LivenessError } from './errors';
import { TEXTS } from './texts';
import type {
  LivenessAction,
  LivenessOptions,
  LivenessStep,
  LivenessTexts,
  LivenessTheme,
} from './types';

/** Every action, in a fixed order. */
export const LIVENESS_ACTIONS: readonly LivenessAction[] = [
  'blink',
  'smile',
  'turn_left',
  'turn_right',
];

const DEFAULT_THEME: LivenessTheme = {
  background: '#FFFFFF',
  text: '#1B1429',
  mutedText: '#6B6480',
  accent: '#7C3AED',
  success: '#10B981',
  ring: '#E5E1EE',
};

/** What native receives: nothing optional, nothing out of range. */
export interface CompleteOptions {
  steps: LivenessStep[];
  texts: LivenessTexts;
  theme: LivenessTheme;
  /** 0 = never. */
  manualCaptureAfter: number;
  turnAngle: number;
  maxPhotoSize: number;
  photoQuality: number;
  brightScreen: boolean;
  haptics: boolean;
  showStepCounter: boolean;
}

/**
 * `front` followed by `count` different random actions.
 *
 * Handy for trying things out. For real checks let your server choose, so a
 * recorded video can't be prepared in advance.
 */
export const createRandomSteps = (
  count = 2,
  actions: readonly LivenessAction[] = LIVENESS_ACTIONS
): LivenessStep[] => {
  const pool = [...new Set(actions)];
  const steps: LivenessStep[] = ['front'];
  while (steps.length <= count && pool.length > 0) {
    steps.push(...pool.splice(Math.floor(Math.random() * pool.length), 1));
  }
  return steps;
};

const withoutUndefined = <T extends object>(value: T | undefined): Partial<T> =>
  Object.fromEntries(
    Object.entries(value ?? {}).filter(([, v]) => v !== undefined)
  ) as Partial<T>;

const numberIn = (
  name: string,
  value: number | undefined,
  fallback: number,
  min: number,
  max: number
): number => {
  if (value === undefined) return fallback;
  if (typeof value !== 'number' || !(value >= min && value <= max)) {
    throw new LivenessError(
      'invalid_options',
      `${name} must be a number from ${min} to ${max}`
    );
  }
  return value;
};

const completeSteps = (
  steps: readonly LivenessStep[] | undefined
): LivenessStep[] => {
  if (steps === undefined) return createRandomSteps();
  for (const step of steps) {
    if (step !== 'front' && !LIVENESS_ACTIONS.includes(step)) {
      throw new LivenessError('invalid_options', `Unknown step "${step}"`);
    }
  }
  // The straight look comes first: it is the clearest photo, and the other
  // steps are measured against it.
  return ['front', ...steps.filter((step) => step !== 'front')];
};

export const completeOptions = (
  options: LivenessOptions = {}
): CompleteOptions => {
  const texts = TEXTS[options.language ?? 'en'];
  if (!texts) {
    throw new LivenessError(
      'invalid_options',
      `No built-in texts for "${options.language}": pass them in "texts"`
    );
  }
  return {
    steps: completeSteps(options.steps),
    texts: { ...texts, ...withoutUndefined(options.texts) },
    theme: { ...DEFAULT_THEME, ...withoutUndefined(options.theme) },
    manualCaptureAfter:
      options.manualCaptureAfter === false
        ? 0
        : numberIn(
            'manualCaptureAfter',
            options.manualCaptureAfter,
            15_000,
            1_000,
            600_000
          ),
    turnAngle: numberIn('turnAngle', options.turnAngle, 25, 15, 45),
    maxPhotoSize: Math.round(
      numberIn('maxPhotoSize', options.maxPhotoSize, 1280, 320, 1920)
    ),
    photoQuality: numberIn('photoQuality', options.photoQuality, 0.88, 0.1, 1),
    brightScreen: options.brightScreen ?? true,
    haptics: options.haptics ?? true,
    showStepCounter: options.showStepCounter ?? true,
  };
};
