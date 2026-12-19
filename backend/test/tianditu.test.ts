import assert from 'node:assert/strict';
import test from 'node:test';
import { parseTiandituAddress, parseTiandituPoint, placeGeocodeKeyword } from '../src/tianditu.js';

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

test('a municipality uses the province when Tianditu returns 市辖区', () => {
  const parsed = parseTiandituAddress({
    status: '0',
    result: {
      formatted_address: '北京市东城区东长安街',
      addressComponent: {
        province: '北京市',
        city: '市辖区',
        county: '东城区',
        road: '东长安街',
      },
    },
  });
  assert.deepEqual(parsed, { city: '北京市', detail: '东城区东长安街' });
});

test('a failed Tianditu response does not invent an address', () => {
  assert.equal(parseTiandituAddress({ status: '1', msg: 'error' }), null);
  assert.equal(parseTiandituAddress(null), null);
});

test('numeric success status still yields a street', () => {
  const parsed = parseTiandituAddress({
    status: 0,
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

test('a newer Tianditu payload still keeps the city and street', () => {
  const parsed = parseTiandituAddress({
    status: '0',
    msg: 'ok',
    result: {
      formatted_address: '北京市西城区西什库大街31号院23东方开元信息科技公司',
      addressComponent: {
        address: '西什库大街31号院23',
        city: '北京市西城区',
        road: '大红罗厂街',
      },
    },
  });
  assert.deepEqual(parsed, { city: '北京市', detail: '大红罗厂街西什库大街31号院23' });
});

test('place geocode keyword keeps one city name', () => {
  assert.equal(placeGeocodeKeyword('南京', '玄武区', '长江路 292 号'), '南京市玄武区长江路292号');
  assert.equal(placeGeocodeKeyword('南京', '玄武区', '南京市玄武区长江路292号'), '南京市玄武区长江路292号');
  assert.equal(placeGeocodeKeyword('南京', '玄武区', ''), '');
});

test('Tianditu geocode keeps a finite coordinate pair', () => {
  assert.deepEqual(parseTiandituPoint({
    status: '0',
    location: { lon: '118.796877', lat: '32.060255', level: '门址' },
  }), { latitude: 32.060255, longitude: 118.796877 });
  assert.equal(parseTiandituPoint({ status: '101', location: {} }), null);
  assert.equal(parseTiandituPoint({ status: '0', location: { lon: 'x', lat: '32' } }), null);
  assert.deepEqual(parseTiandituPoint({
    status: 0,
    location: { lon: '118.796877', lat: '32.060255' },
  }), { latitude: 32.060255, longitude: 118.796877 });
});
