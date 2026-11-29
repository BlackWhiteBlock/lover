export type OutingRole = 'initiator' | 'recipient';

export function outingRole(
  initiatorId: string,
  recipientId: string,
  userId: string,
): OutingRole | null {
  if (userId === initiatorId) return 'initiator';
  if (userId === recipientId) return 'recipient';
  return null;
}

/** 普通上传，或已完成的邀约时光，才进入瀑布和近期掠影。 */
export function isPublishedMedia(origin: string, outingCompletedAt: Date | string | null | undefined) {
  return origin !== 'outing' || outingCompletedAt != null;
}

export function canCompleteOuting(assetCount: number) {
  return assetCount >= 1;
}

/** 同一城市里换一个：尽量不立刻重复上一处。 */
export function pickNextPlace<T extends { id: string }>(places: T[], excludeId: string | null): T | null {
  const pool = excludeId ? places.filter((place) => place.id !== excludeId) : places;
  const source = pool.length > 0 ? pool : places;
  if (!source.length) return null;
  const index = Math.floor(Math.random() * source.length);
  return source[index] ?? null;
}
