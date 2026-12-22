import { buildApp } from './app.js';
import { loadConfig } from './config.js';
import { fillOutingPlaceCoordinates } from './fill-outing-place-coordinates.js';
import { seedOutingPlaceImages } from './seed-outing-place-images.js';
import { seedReviewAccount } from './seed-review-account.js';

const config = loadConfig();
const app = await buildApp(config);

try {
  await app.listen({ host: config.host, port: config.port });
  app.log.info(
    {
      storageProvider: config.storage.provider,
      qiniuBucket: config.storage.provider === 'qiniu' ? config.storage.qiniu.bucket : undefined,
      qiniuDownloadDomain:
        config.storage.provider === 'qiniu' ? config.storage.qiniu.downloadDomain : undefined,
    },
    'storage backend ready',
  );
} catch (error) {
  app.log.error(error);
  process.exitCode = 1;
  await app.close();
}

if (!process.exitCode) {
  void seedReviewAccount(config)
    .then(() => {
      app.log.info({ phones: ['18900000001', '18900000002', '18900000003'] }, 'review account ready');
    })
    .catch((error) => {
      app.log.error(error, 'review account seed failed');
    });
  void seedOutingPlaceImages(config)
    .then((uploaded) => {
      if (uploaded.length) app.log.info({ places: uploaded }, 'outing place images stored');
    })
    .catch((error) => {
      app.log.error(error, 'outing place image seed failed');
    });
  void fillOutingPlaceCoordinates(config)
    .then((filled) => {
      if (filled) app.log.info({ filled }, 'outing place coordinates filled');
    })
    .catch((error) => {
      app.log.error(error, 'outing place coordinate fill failed');
    });
}
