import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import test from 'node:test';
import { signHarmonyJwt } from '../src/push.js';

test('harmony push jwt is a PS256 service-account token valid for one hour', () => {
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  const pem = privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const now = 1_700_000_000;
  const token = signHarmonyJwt('key-1', 'sub-account', pem, now);
  const [headerPart, payloadPart] = token.split('.');
  assert.ok(headerPart);
  assert.ok(payloadPart);
  const header = JSON.parse(Buffer.from(headerPart, 'base64url').toString('utf8')) as {
    alg: string;
    kid: string;
    typ: string;
  };
  const payload = JSON.parse(Buffer.from(payloadPart, 'base64url').toString('utf8')) as {
    aud: string;
    iss: string;
    iat: number;
    exp: number;
  };
  assert.equal(header.alg, 'PS256');
  assert.equal(header.kid, 'key-1');
  assert.equal(header.typ, 'JWT');
  assert.equal(payload.aud, 'https://oauth-login.cloud.huawei.com/oauth2/v3/token');
  assert.equal(payload.iss, 'sub-account');
  assert.equal(payload.iat, now);
  assert.equal(payload.exp, now + 3600);
});
