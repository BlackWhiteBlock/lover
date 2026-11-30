import assert from 'node:assert/strict';
import test from 'node:test';
import { gcj02ToWgs84, parseAmapLocation } from '../src/outing-geocode.js';

test('Amap locations are converted toward the phone coordinate system', () => {
  const point = parseAmapLocation({
    status: '1',
    geocodes: [{ location: '118.796877,32.060255' }],
  });
  assert.ok(point);
  assert.ok(Math.abs(point.latitude - 32.060255) < 0.01);
  assert.ok(Math.abs(point.longitude - 118.796877) < 0.01);
  assert.notEqual(point.latitude, 32.060255);
});

test('a failed Amap response does not invent a coordinate', () => {
  assert.equal(parseAmapLocation({ status: '0', geocodes: [] }), null);
  assert.equal(parseAmapLocation(null), null);
});

test('coordinates outside China stay unchanged', () => {
  assert.deepEqual(gcj02ToWgs84(40.7, -74), { latitude: 40.7, longitude: -74 });
});
