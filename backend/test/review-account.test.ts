import assert from 'node:assert/strict';
import test from 'node:test';
import { inflateSync } from 'node:zlib';
import { isReviewCode, isReviewPhone, REVIEW_CODE, REVIEW_PHONE } from '../src/review-account.js';
import { reviewPortrait } from '../src/review-portrait.js';

test('review code only unlocks the review phone', () => {
  assert.equal(isReviewPhone(REVIEW_PHONE), true);
  assert.equal(isReviewPhone(`+86 ${REVIEW_PHONE}`), true);
  assert.equal(isReviewPhone('18900000002'), false);
  assert.equal(isReviewPhone('13900000001'), false);
  assert.equal(isReviewCode(REVIEW_PHONE, REVIEW_CODE), true);
  assert.equal(isReviewCode('18900000002', REVIEW_CODE), false);
  assert.equal(isReviewCode(REVIEW_PHONE, '000000'), false);
  assert.equal(REVIEW_CODE, '261203');
});

test('review portraits are png images', () => {
  for (let index = 0; index < 4; index += 1) {
    const png = reviewPortrait(index);
    assert.equal(png.subarray(0, 8).toString('hex'), '89504e470d0a1a0a');
    assert.ok(png.length > 500);
    const idatLengthOffset = 33;
    const idatLength = png.readUInt32BE(idatLengthOffset);
    const idat = png.subarray(idatLengthOffset + 8, idatLengthOffset + 8 + idatLength);
    const raw = inflateSync(idat);
    assert.equal(raw.length, (480 * 3 + 1) * 640);
  }
});
