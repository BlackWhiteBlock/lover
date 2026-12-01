import assert from 'node:assert/strict';
import test from 'node:test';
import { letterHistoryFilterClause } from '../src/modules/letters.js';

test('letter history filters map to parameter-safe SQL clauses', () => {
  assert.equal(letterHistoryFilterClause('all'), '');
  assert.equal(letterHistoryFilterClause('received'), 'and l.sender_id <> $1');
  assert.equal(letterHistoryFilterClause('sent'), 'and l.sender_id = $1');
  assert.equal(letterHistoryFilterClause('capsule'), "and l.type = 'capsule'");
});
