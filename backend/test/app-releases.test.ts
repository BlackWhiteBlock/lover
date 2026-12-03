import assert from 'node:assert/strict';
import test from 'node:test';
import { APP_RELEASE_FOLDER, isReleasePackageKey, releasePackageKey } from '../src/modules/app-releases.js';

test('release packages stay in the dedicated qiniu folder', () => {
  const android = releasePackageKey('android');
  const harmony = releasePackageKey('harmony');
  assert.equal(android.startsWith(`${APP_RELEASE_FOLDER}/`), true);
  assert.equal(android.includes(`${APP_RELEASE_FOLDER}/android-`), true);
  assert.equal(android.endsWith('.apk'), true);
  assert.equal(harmony.endsWith('.hap'), true);
  assert.equal(android.split('/').length, 2);
  assert.equal(isReleasePackageKey(android, 'android'), true);
  assert.equal(isReleasePackageKey(harmony, 'harmony'), true);
  assert.equal(isReleasePackageKey(android, 'harmony'), false);
  assert.equal(isReleasePackageKey('couples/space/images/a.jpg', 'android'), false);
  assert.equal(isReleasePackageKey('app-releases/nested/android-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.apk', 'android'), false);
});
