import type { UserInfo } from '@vben/types';

import { requestClient } from '#/api/request';

/**
 * 获取用户信息
 */
export async function getUserInfoApi() {
  const result = await requestClient.get<{
    admin: { displayName: string; id: string; username: string };
  }>('/admin/me');
  return {
    avatar: '',
    desc: '运营管理员',
    homePath: '/dashboard',
    realName: result.admin.displayName,
    roles: ['admin'],
    token: '',
    userId: result.admin.id,
    username: result.admin.username,
  } satisfies UserInfo;
}
