import assert from 'node:assert/strict';
import test from 'node:test';
import { mergeAnniversaryUpdate } from '../src/modules/anniversaries.js';

const current = {
  id: '3c655ac3-0862-440d-ad12-7ffb2fceef84',
  title: '正式在一起',
  date: '2024-05-20',
  type: 'yearly',
  coverAssetId: null,
  createdBy: '18900000001',
  createdAt: '2026-07-14T12:00:00.000Z',
  space_id: 'space-id',
};

test('anniversary update keeps stored fields and ignores database metadata', () => {
  assert.deepEqual(
    mergeAnniversaryUpdate(current, { title: '在一起的日子', date: '2024-05-21', type: 'milestone' }),
    {
      title: '在一起的日子',
      date: '2024-05-21',
      type: 'milestone',
      coverAssetId: null,
    },
  );
});

test('anniversary partial update keeps the original title and date', () => {
  assert.deepEqual(
    mergeAnniversaryUpdate(current, { type: 'milestone' }),
    {
      title: '正式在一起',
      date: '2024-05-20',
      type: 'milestone',
      coverAssetId: null,
    },
  );
});
