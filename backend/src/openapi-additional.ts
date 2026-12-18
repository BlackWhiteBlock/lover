const bearer = [{ bearerAuth: [] }];
const objectSchema = { type: 'object', additionalProperties: true } as const;
const json = {
  description: '成功',
  content: { 'application/json': { schema: objectSchema } },
} as const;
const ok = (summary: string, method: 'get' | 'post' | 'put' | 'delete' = 'get') => ({
  [method]: { summary, security: bearer, responses: { '200': json } },
});
const id = {
  name: 'id', in: 'path', required: true, schema: { type: 'string', format: 'uuid' },
} as const;
const assetId = {
  name: 'assetId', in: 'path', required: true, schema: { type: 'string', format: 'uuid' },
} as const;
const withId = (summary: string, methods: ('get' | 'post' | 'delete')[]) => Object.fromEntries(
  methods.map((method) => [method, {
    summary,
    security: bearer,
    parameters: [id],
    responses: { '200': json },
  }]),
);

export const additionalOpenApiPaths = {
  '/openapi.json': {
    get: {
      summary: 'OpenAPI 原始文档',
      responses: { '200': json },
    },
  },
  '/private-media/{assetId}': {
    get: {
      tags: ['Media'],
      summary: '读取带签名的本地私有资产',
      parameters: [
        assetId,
        { name: 'token', in: 'query', required: true, schema: { type: 'string' } },
      ],
      responses: {
        '200': { description: '资产流', content: { 'application/octet-stream': { schema: { type: 'string', format: 'binary' } } } },
      },
    },
  },
  '/api/media/years': ok('媒体年份列表'),
  '/api/media/same-day': ok('对方在选定日期已发布的时光'),
  '/api/media/unread-summary': ok('媒体未读摘要'),
  '/api/media/unread': ok('未读媒体列表'),
  '/api/media/{id}/read': withId('标记单条媒体已读', ['post']),
  '/api/media/read': ok('批量标记媒体已读', 'post'),
  '/api/letters/unread-summary': ok('信件未读摘要'),
  '/api/letters/{id}/open': withId('打开并标记信件已读', ['post']),
  '/api/outing-place-images/{id}': {
    get: {
      tags: ['Outings'],
      summary: '读取地点图片',
      parameters: [id],
      responses: {
        '200': { description: '图片', content: { 'image/*': { schema: { type: 'string', format: 'binary' } } } },
      },
    },
  },
  '/api/legal-links': {
    get: {
      summary: '隐私政策和用户协议地址',
      responses: { '200': json },
    },
  },
  '/api/app-version': {
    get: {
      summary: '检查 App 是否有新版本',
      responses: { '200': json },
    },
  },
  '/api/outing-place-categories': ok('出行地点分类'),
  '/api/outing-cities': ok('可去的城市'),
  '/api/outing-places': ok('可选出行地点'),
  '/api/outings/visited-places': ok('已去过地点'),
  '/api/outings/favorite-places': {
    ...ok('我们喜欢的地址'),
    ...ok('收藏我们喜欢的地址', 'post'),
  },
  '/api/outings/favorite-places/{id}': withId('取消收藏地址', ['delete']),
  '/api/outings/current': ok('当前待处理邀约'),
  '/api/outings/pending': ok('待回应邀约列表'),
  '/api/outings/history': ok('邀约记录'),
  '/api/outings/pending-memories': ok('待补全出行时光'),
  '/api/outings/here': ok('当前位置街道', 'post'),
  '/api/push/device': ok('登记厂商推送设备', 'put'),
  '/api/push/device/unregister': ok('取消推送设备', 'post'),
  '/api/outings': {
    post: {
      tags: ['Outings'],
      summary: '创建出行邀约',
      security: bearer,
      requestBody: {
        required: true,
        content: { 'application/json': { schema: {
          type: 'object', additionalProperties: false,
          required: ['placeId', 'meetAt'],
          properties: {
            placeId: { type: 'string', format: 'uuid' },
            recordMemory: { type: 'boolean', default: true },
            meetAt: { type: 'string', format: 'date-time' },
          },
        } } },
      },
      responses: { '201': json, '409': json },
    },
  },
  '/api/outings/{id}/cancel': withId('取消出行邀约', ['post']),
  '/api/outings/{id}/decline': withId('拒绝出行邀约', ['post']),
  '/api/outings/{id}/accept': withId('接受出行邀约', ['post']),
  '/api/outings/{id}/complete': withId('完成出行时光', ['post']),
  '/api/outings/{id}/memory': withId('补记时光草稿', ['post']),
  '/api/outings/{id}': withId('删除或取消出行记录', ['delete']),
  '/api/admin/auth/login': ok('管理员登录', 'post'),
  '/api/admin/auth/logout': ok('管理员退出', 'post'),
  '/api/admin/me': ok('当前管理员'),
  '/api/admin/dashboard': ok('管理概览'),
  '/api/admin/users': ok('用户列表'),
  '/api/admin/users/{id}': withId('用户详情', ['get']),
  '/api/admin/users/{id}/disable': withId('停用用户', ['post']),
  '/api/admin/users/{id}/enable': withId('启用用户', ['post']),
  '/api/admin/couple-links': ok('情侣关系列表'),
  '/api/admin/couple-binds': ok('绑定请求列表'),
  '/api/admin/outing-cities': ok('出行城市列表'),
  '/api/admin/outing-place-categories': {
    ...ok('地点分类列表'),
    ...ok('创建地点分类', 'post'),
  },
  '/api/admin/outing-place-categories/{id}': withId('更新或删除地点分类', ['post', 'delete']),
  '/api/admin/outing-places': {
    ...ok('地点列表'),
    ...ok('创建地点', 'post'),
  },
  '/api/admin/outing-places/import-template': {
    get: {
      summary: '下载地点导入模板', security: bearer,
      responses: { '200': { description: 'Excel 文件', content: {
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': {
          schema: { type: 'string', format: 'binary' },
        },
      } } },
    },
  },
  '/api/admin/outing-places/import-preview': ok('预览地点导入', 'post'),
  '/api/admin/outing-places/import': ok('确认地点导入', 'post'),
  '/api/admin/outing-places/import-jobs': ok('开始地点导入任务', 'post'),
  '/api/admin/outing-places/import-jobs/{id}': ok('查询地点导入进度'),
  '/api/admin/outing-places/{id}': withId('更新或删除地点', ['post', 'delete']),
  '/api/admin/outing-places/{id}/image': withId('更新地点图片', ['post']),
  '/api/admin/outings': ok('出行邀约列表'),
  '/api/admin/app-releases/upload-grant': ok('申请安装包直传七牛', 'post'),
  '/api/admin/app-releases': {
    ...ok('版本列表'),
    ...ok('登记已上传的版本', 'post'),
  },
  '/api/admin/app-releases/{id}/publish': ok('发布版本', 'post'),
  '/api/admin/app-releases/{id}/archive': ok('下线版本', 'post'),
  '/api/admin/app-releases/{id}': withId('更新或删除版本', ['post', 'delete']),
  '/api/admin/legal-links': {
    ...ok('查看协议地址'),
    ...ok('保存协议地址', 'post'),
  },
  '/api/admin/review-login': {
    ...ok('查看审核账号开关'),
    ...ok('保存审核账号开关', 'post'),
  },
  '/api/account/phone/current/code': ok('发送当前手机号验证码', 'post'),
  '/api/account/phone/current': ok('验证当前手机号', 'post'),
  '/api/account/phone/code': ok('发送新手机号验证码', 'post'),
  '/api/account/phone': ok('更换手机号', 'post'),
  '/api/account/deletion': ok('注销账号', 'post'),
  '/api/feedback': {
    post: {
      summary: '官网寄出一条意见',
      responses: { '201': json },
    },
  },
  '/api/qiniu/censor/callback/{token}': {
    post: {
      summary: '七牛增量审核回调',
      parameters: [{ name: 'token', in: 'path', required: true, schema: { type: 'string' } }],
      responses: { '200': json },
    },
  },
  '/api/admin/censor-records': ok('图片审核记录'),
  '/api/admin/censor-records/{id}': ok('图片审核详情'),
  '/api/admin/censor-records/{id}/takedown': ok('确认违规并下架', 'post'),
  '/api/admin/censor-records/{id}/dismiss': ok('把审核记录标为误报', 'post'),
  '/api/admin/feedback': ok('查询寄来的意见'),
  '/api/admin/feedback/{id}/status': withId('更新工单状态', ['post']),
  '/api/admin/quotes': {
    ...ok('每日寄语列表'),
    ...ok('创建每日寄语', 'post'),
  },
  '/api/admin/quotes/{id}': withId('更新或删除每日寄语', ['post', 'delete']),
} as const;
