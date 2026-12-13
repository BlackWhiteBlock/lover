import type { RouteRecordRaw } from 'vue-router';

const routes: RouteRecordRaw[] = [
  {
    component: () => import('#/views/lover/users/index.vue'),
    meta: { icon: 'lucide:users', order: 10, title: '用户' },
    name: 'Users',
    path: '/users',
  },
  {
    component: () => import('#/views/lover/users/detail.vue'),
    meta: { activePath: '/users', hideInMenu: true, title: '用户详情' },
    name: 'UserDetail',
    path: '/users/:id',
  },
  {
    component: () => import('#/views/lover/couples/index.vue'),
    meta: { icon: 'lucide:heart', order: 20, title: '关系' },
    name: 'Couples',
    path: '/couples',
  },
  {
    meta: { icon: 'lucide:map-pin', order: 30, title: '去哪玩' },
    name: 'Outing',
    path: '/outing',
    children: [
      {
        component: () => import('#/views/lover/places/index.vue'),
        meta: { title: '地点' },
        name: 'OutingPlaces',
        path: '/outing-places',
      },
      {
        component: () => import('#/views/lover/categories/index.vue'),
        meta: { title: '类型' },
        name: 'OutingCategories',
        path: '/outing-categories',
      },
      {
        component: () => import('#/views/lover/outings/index.vue'),
        meta: { title: '邀约' },
        name: 'Outings',
        path: '/outings',
      },
    ],
  },
  {
    component: () => import('#/views/lover/feedback/index.vue'),
    meta: { icon: 'lucide:inbox', order: 58, title: '工单' },
    name: 'Feedback',
    path: '/feedback',
  },
  {
    component: () => import('#/views/lover/censor/index.vue'),
    meta: { icon: 'lucide:shield-alert', order: 57, title: '图片审核' },
    name: 'CensorRecords',
    path: '/censor-records',
  },
  {
    component: () => import('#/views/lover/review-login/index.vue'),
    meta: { icon: 'lucide:key-round', order: 56, title: '审核账号' },
    name: 'ReviewLogin',
    path: '/review-login',
  },
  {
    component: () => import('#/views/lover/legal/index.vue'),
    meta: { icon: 'lucide:file-text', order: 55, title: '协议' },
    name: 'LegalLinks',
    path: '/legal-links',
  },
  {
    component: () => import('#/views/lover/releases/index.vue'),
    meta: { icon: 'lucide:smartphone', order: 50, title: '版本' },
    name: 'AppReleases',
    path: '/app-releases',
  },
  {
    component: () => import('#/views/lover/quotes/index.vue'),
    meta: { icon: 'lucide:quote', order: 40, title: '每日一句' },
    name: 'Quotes',
    path: '/quotes',
  },
];

export default routes;
