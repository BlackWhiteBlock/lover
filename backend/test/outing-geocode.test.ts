import assert from 'node:assert/strict';
import test from 'node:test';
import { gcj02ToWgs84, parseAmapLocation, parseAmapRegeo, wgs84ToGcj02 } from '../src/outing-geocode.js';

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

test('a phone coordinate converted for Amap comes back close to itself', () => {
  const gcj = wgs84ToGcj02(32.060255, 118.796877);
  const back = gcj02ToWgs84(gcj.latitude, gcj.longitude);
  assert.ok(Math.abs(back.latitude - 32.060255) < 0.0002);
  assert.ok(Math.abs(back.longitude - 118.796877) < 0.0002);
});

test('Amap reverse geocode keeps the street and drops the city name', () => {
  assert.deepEqual(parseAmapRegeo({
    status: '1',
    regeocode: {
      formatted_address: '江苏省南京市鼓楼区湖南路街道中央路1号',
      addressComponent: {
        city: '南京市',
        district: '鼓楼区',
        township: '湖南路街道',
        streetNumber: { street: '中央路', number: '1号' },
      },
    },
  }), { city: '南京市', detail: '鼓楼区湖南路街道中央路1号' });
  assert.equal(parseAmapRegeo({ status: '0' }), null);
});

test('coordinates outside China stay unchanged', () => {
  assert.deepEqual(gcj02ToWgs84(40.7, -74), { latitude: 40.7, longitude: -74 });
});
