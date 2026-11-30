import assert from 'node:assert/strict';
import test from 'node:test';
import { outingCities, outingCityAreas } from '../src/outing-cities.js';

test('Nanjing districts are available for the place dropdown', () => {
  const areas = outingCityAreas('南京');
  assert.ok(areas);
  assert.equal(outingCities.length, 1);
  for (const area of ['玄武区', '秦淮区', '建邺区', '鼓楼区', '江宁区', '高淳区']) {
    assert.equal(areas.includes(area), true);
  }
  assert.equal(outingCityAreas('苏州'), undefined);
});
