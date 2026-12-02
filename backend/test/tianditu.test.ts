import assert from 'node:assert/strict';
import test from 'node:test';
import { parseTiandituAddress } from '../src/tianditu.js';

test('Tianditu reverse geocode keeps the street and drops the city name', () => {
  const parsed = parseTiandituAddress({
    status: '0',
    result: {
      formatted_address: '江苏省南京市玄武区梅园新村街道长江路292号',
      addressComponent: {
        province: '江苏省',
        city: '南京市',
        county: '玄武区',
        town: '梅园新村街道',
        road: '长江路',
        address: '292号',
      },
    },
  });
  assert.deepEqual(parsed, { city: '南京市', detail: '玄武区梅园新村街道长江路292号' });
});

test('a failed Tianditu response does not invent an address', () => {
  assert.equal(parseTiandituAddress({ status: '1', msg: 'error' }), null);
  assert.equal(parseTiandituAddress(null), null);
});
