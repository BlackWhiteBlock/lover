import assert from 'node:assert/strict';
import test from 'node:test';
import { createHash } from 'node:crypto';
import { md5Hex, oppoAuthSign, sha256Hex, vivoAuthSign } from '../src/push-sign.js';

test('oppo auth sign is sha256 of key, timestamp and master secret', () => {
  const sign = oppoAuthSign('app-key', '1700000000000', 'master-secret');
  assert.equal(sign, sha256Hex('app-key1700000000000master-secret'));
  assert.equal(sign, createHash('sha256').update('app-key1700000000000master-secret').digest('hex'));
});

test('vivo auth sign is md5 of app id, key, timestamp and secret', () => {
  const sign = vivoAuthSign('100', 'vivo-key', '1700000000000', 'vivo-secret');
  assert.equal(sign, md5Hex('100vivo-key1700000000000vivo-secret'));
});
