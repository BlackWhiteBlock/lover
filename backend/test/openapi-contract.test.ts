import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import test from 'node:test';
import { openApiDocument } from '../src/openapi.js';

const methods = new Set(['get', 'post', 'put', 'patch', 'delete']);
const normalizePath = (route: string) => route.replace(/:([A-Za-z0-9_]+)/g, '{$1}');

test('OpenAPI documents every implemented static Fastify route and method', async () => {
  const sourceDir = path.resolve(import.meta.dirname, '../src');
  const moduleDir = path.join(sourceDir, 'modules');
  const files = [
    path.join(sourceDir, 'app.ts'),
    ...(await fs.readdir(moduleDir))
      .filter((name) => name.endsWith('.ts'))
      .map((name) => path.join(moduleDir, name)),
  ];
  const implemented = new Set<string>();
  for (const file of files) {
    const source = await fs.readFile(file, 'utf8');
    for (const match of source.matchAll(/\bapp\.(get|post|put|patch|delete)\(\s*['`]([^'`]+)['`]/g)) {
      implemented.add(`${match[1]!.toLowerCase()} ${normalizePath(match[2]!)}`);
    }
  }

  const documented = new Set<string>();
  for (const [route, pathItem] of Object.entries(openApiDocument.paths)) {
    for (const method of Object.keys(pathItem)) {
      if (methods.has(method)) documented.add(`${method} ${route}`);
    }
  }
  assert.deepEqual(
    [...implemented].filter((operation) => !documented.has(operation)).sort(),
    [],
    'implemented operations missing from OpenAPI',
  );
  assert.deepEqual(
    [...documented].filter((operation) => !implemented.has(operation)).sort(),
    [],
    'OpenAPI operations without an implementation',
  );
});

test('every successful OpenAPI response declares a payload schema', () => {
  for (const [route, pathItem] of Object.entries(openApiDocument.paths)) {
    for (const [method, operation] of Object.entries(pathItem)) {
      if (!methods.has(method)) continue;
      const responses = (operation as { responses: Record<string, {
        content?: Record<string, { schema?: unknown }>;
      }> }).responses;
      const success = Object.entries(responses).filter(([status]) => /^2\d\d$/.test(status));
      assert.ok(success.length > 0, `${method.toUpperCase()} ${route} has no success response`);
      for (const [status, response] of success) {
        const media = Object.values(response.content ?? {});
        assert.ok(
          media.some((entry) => entry.schema),
          `${method.toUpperCase()} ${route} ${status} has no response schema`,
        );
      }
    }
  }
});

test('critical contract shapes match runtime semantics', () => {
  const schemas = openApiDocument.components.schemas;
  assert.ok('user' in schemas.MeResponse.properties);
  assert.ok('clearCoupleCover' in schemas.PatchMeRequest.properties);
  assert.ok('removeAssetPartIds' in schemas.UpdateMediaRequest.properties);
  assert.ok('readAt' in schemas.PartnerActivity.properties);
  assert.ok('requestBody' in openApiDocument.paths['/api/auth/refresh'].post);
  assert.ok('429' in openApiDocument.paths['/api/auth/refresh'].post.responses);
});

test('media creation accepts an optional job key and returns a MediaItem on replay', () => {
  const post = openApiDocument.paths['/api/media'].post;
  const header = post.parameters.find((param) => param.name === 'Idempotency-Key');
  assert.equal(header?.in, 'header');
  assert.equal(header?.required, false);
  assert.deepEqual(header?.schema, {
    type: 'string', minLength: 1, maxLength: 80, pattern: '^[a-zA-Z0-9_-]{1,80}$',
  });
  assert.equal(post.responses['201'].content['application/json'].schema.$ref, '#/components/schemas/MediaItem');
  assert.ok('400' in post.responses && '404' in post.responses);
  assert.deepEqual(openApiDocument.components.schemas.CreateMediaRequest.required, ['mediaDate', 'assets']);
});
