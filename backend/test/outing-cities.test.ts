import assert from 'node:assert/strict';
import test from 'node:test';
import { initialOutingCities } from '../src/outing-cities.js';

test('Nanjing districts are available for the place dropdown', () => {
  const nanjing = initialOutingCities.find((item) => item.city === '南京');
  assert.ok(nanjing);
  assert.equal(initialOutingCities.length, 1);
  for (const area of ['玄武区', '秦淮区', '建邺区', '鼓楼区', '江宁区', '高淳区']) {
    assert.equal(nanjing.areas.includes(area), true);
  }
});
