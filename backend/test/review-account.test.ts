import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import test from 'node:test';
import { isReviewCode, isReviewPhone, REVIEW_CODE, REVIEW_PARTNER_PHONE, REVIEW_PHONE, REVIEW_SOLO_PHONE } from '../src/review-account.js';

const REVIEW_PHOTOS = ['walk.jpg', 'together.jpg', 'dinner.jpg', 'birthday.jpg'];

test('review code unlocks the bound couple and the solo demo phone', () => {
  assert.equal(isReviewPhone(REVIEW_PHONE), true);
  assert.equal(isReviewPhone(`+86 ${REVIEW_PHONE}`), true);
  assert.equal(isReviewPhone(REVIEW_PARTNER_PHONE), false);
  assert.equal(isReviewPhone('13900000001'), false);
  assert.equal(isReviewCode(REVIEW_PHONE, REVIEW_CODE), true);
  assert.equal(isReviewCode(REVIEW_PARTNER_PHONE, REVIEW_CODE), true);
  assert.equal(isReviewCode(`+86 ${REVIEW_PARTNER_PHONE}`, REVIEW_CODE), true);
  assert.equal(isReviewCode(REVIEW_SOLO_PHONE, REVIEW_CODE), true);
  assert.equal(isReviewCode(REVIEW_PHONE, '000000'), false);
  assert.equal(isReviewCode('13900000001', REVIEW_CODE), false);
  assert.equal(REVIEW_CODE, '261203');
});

test('review photos are real jpeg files', async () => {
  for (const file of REVIEW_PHOTOS) {
    const bytes = await readFile(path.resolve('assets/review', file));
    assert.equal(bytes[0], 0xff);
    assert.equal(bytes[1], 0xd8);
    assert.ok(bytes.length > 20_000, file);
  }
});
