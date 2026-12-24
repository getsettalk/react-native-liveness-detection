import assert from 'node:assert/strict';
import { test } from 'node:test';
import { toLivenessError, LivenessError } from '../../lib/module/errors.js';
import {
  completeOptions,
  createRandomSteps,
  LIVENESS_ACTIONS,
} from '../../lib/module/options.js';
import { TEXTS } from '../../lib/module/texts.js';

const invalid = (options) =>
  assert.throws(
    () => completeOptions(options),
    (e) => e instanceof LivenessError && e.code === 'invalid_options'
  );

test('random steps: front first, then different actions', () => {
  for (let i = 0; i < 200; i++) {
    const [first, ...rest] = createRandomSteps(3);
    assert.equal(first, 'front');
    assert.equal(rest.length, 3);
    assert.equal(new Set(rest).size, 3);
  }
  assert.equal(createRandomSteps(99).length, 1 + LIVENESS_ACTIONS.length);
  assert.deepEqual(createRandomSteps(0), ['front']);
  assert.deepEqual(createRandomSteps(2, ['blink', 'blink']), ['front', 'blink']);
});

test('defaults are complete', () => {
  const o = completeOptions();
  assert.equal(o.steps.length, 3);
  assert.equal(o.manualCaptureAfter, 15000);
  assert.deepEqual(o.texts, TEXTS.en);
  assert.ok(Object.values(o).every((v) => v !== undefined));
});

test('front is always the first step, once', () => {
  assert.deepEqual(completeOptions({ steps: ['blink'] }).steps, ['front', 'blink']);
  assert.deepEqual(completeOptions({ steps: ['smile', 'front'] }).steps, ['front', 'smile']);
  assert.deepEqual(completeOptions({ steps: [] }).steps, ['front']);
});

test('texts and theme are merged; undefined keeps the default', () => {
  const o = completeOptions({
    language: 'hi',
    texts: { good: 'OK', close: undefined },
    theme: { accent: '#000', text: undefined },
  });
  assert.equal(o.texts.good, 'OK');
  assert.equal(o.texts.close, TEXTS.hi.close);
  assert.equal(o.theme.accent, '#000');
  assert.equal(o.theme.text, '#1B1429');
});

test('every language has every text', () => {
  const keys = Object.keys(TEXTS.en).sort();
  for (const [language, texts] of Object.entries(TEXTS)) {
    assert.deepEqual(Object.keys(texts).sort(), keys, language);
    assert.ok(Object.values(texts).every(Boolean), language);
  }
});

test('manual capture can be turned off', () => {
  assert.equal(completeOptions({ manualCaptureAfter: false }).manualCaptureAfter, 0);
});

test('wrong options are refused', () => {
  invalid({ steps: ['nod'] });
  invalid({ language: 'xx' });
  invalid({ turnAngle: 90 });
  invalid({ photoQuality: 0 });
  invalid({ maxPhotoSize: NaN });
  invalid({ manualCaptureAfter: 0 });
  invalid({ manualCaptureAfter: '5000' });
});

test('native errors keep their code', () => {
  assert.equal(toLivenessError({ code: 'cancelled', message: 'x' }).code, 'cancelled');
  assert.equal(toLivenessError({ code: 'EWHATEVER' }).code, 'unknown');
  assert.equal(toLivenessError(undefined).code, 'unknown');
  const e = new LivenessError('busy');
  assert.equal(toLivenessError(e), e);
});
