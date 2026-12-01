<script lang="ts" setup>
import { onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';

import {
  Button,
  Card,
  Descriptions,
  DescriptionsItem,
  Empty,
  Popconfirm,
  Table,
  Tag,
  message,
} from 'ant-design-vue';

import {
  disableUser,
  enableUser,
  formatAdminTime,
  getUser,
  type AdminUserDetail,
} from '#/api/lover';

const route = useRoute();
const router = useRouter();
const detail = ref<AdminUserDetail | null>(null);
const errorText = ref('');

const bindColumns = [
  { dataIndex: 'outgoing', title: '方向', key: 'outgoing' },
  { dataIndex: 'requesterNickname', title: '发起人' },
  { dataIndex: 'requesterPhone', title: '发起手机号' },
  { dataIndex: 'targetNickname', title: '对方' },
  { dataIndex: 'targetPhone', title: '对方手机号' },
  { dataIndex: 'status', title: '状态', key: 'bindStatus' },
  { dataIndex: 'createdAt', title: '发起时间', key: 'time' },
  { dataIndex: 'resolvedAt', title: '处理时间', key: 'resolved' },
];

const anniversaryColumns = [
  { dataIndex: 'title', title: '名称' },
  { dataIndex: 'anniversaryDate', title: '日期' },
  { dataIndex: 'type', title: '类型', key: 'anniversaryType' },
  { dataIndex: 'ownership', title: '归属', key: 'ownership' },
];

const outingColumns = [
  { dataIndex: 'placeName', title: '地点' },
  { dataIndex: 'role', title: '角色', key: 'role' },
  { dataIndex: 'status', title: '状态', key: 'outingStatus' },
  { dataIndex: 'meetAt', title: '约定时间', key: 'meet' },
  { dataIndex: 'createdAt', title: '发起时间', key: 'time' },
];

const unbindColumns = [
  { dataIndex: 'requestedByUser', title: '发起方', key: 'requested' },
  { dataIndex: 'status', title: '状态', key: 'unbindStatus' },
  { dataIndex: 'createdAt', title: '发起时间', key: 'time' },
  { dataIndex: 'resolvedAt', title: '处理时间', key: 'resolved' },
];

const auditColumns = [
  { dataIndex: 'createdAt', title: '时间', key: 'time' },
  { dataIndex: 'adminName', title: '管理员' },
  { dataIndex: 'summary', title: '操作' },
];

const bindStatusText: Record<string, string> = {
  accepted: '已同意',
  cancelled: '已取消',
  expired: '已过期',
  pending: '待回应',
  rejected: '已拒绝',
};

const outingStatusText: Record<string, string> = {
  accepted: '已约好',
  cancelled: '已取消',
  declined: '下次再说',
  pending: '待回应',
};

const unbindStatusText: Record<string, string> = {
  cancelled: '已取消',
  confirmed: '已解除',
  pending: '待确认',
};

function genderText(value: string | null) {
  if (value === 'male') return '男';
  if (value === 'female') return '女';
  if (value === 'unspecified') return '未说明';
  return '未填';
}

async function load() {
  errorText.value = '';
  try {
    detail.value = await getUser(String(route.params.id));
  } catch {
    detail.value = null;
    errorText.value = '用户详情加载失败';
  }
}

async function toggle() {
  const user = detail.value?.user;
  if (!user) return;
  if (user.disabledAt) {
    await enableUser(user.id);
    message.success('已解封');
  } else {
    await disableUser(user.id);
    message.success('已封禁，对方需要重新登录');
  }
  await load();
}

onMounted(load);
watch(() => route.params.id, load);
</script>

<template>
  <div class="p-4">
    <Button class="mb-4" @click="router.push('/users')">返回</Button>
    <Card v-if="errorText">
      <Empty :description="errorText" />
      <Button class="mt-4" type="primary" @click="load">重试</Button>
    </Card>
    <template v-else-if="detail">
      <Card title="账号">
        <Descriptions :column="2">
          <DescriptionsItem label="手机号">{{ detail.user.phone }}</DescriptionsItem>
          <DescriptionsItem label="昵称">{{ detail.user.nickname }}</DescriptionsItem>
          <DescriptionsItem label="性别">{{ genderText(detail.user.gender) }}</DescriptionsItem>
          <DescriptionsItem label="生日">{{ detail.user.birthday || '未填' }}</DescriptionsItem>
          <DescriptionsItem label="资料">
            {{ detail.user.profileCompleted ? '已完善' : '未完善' }}
          </DescriptionsItem>
          <DescriptionsItem label="头像">
            {{ detail.user.hasAvatar ? '已设置' : '未设置' }}
          </DescriptionsItem>
          <DescriptionsItem label="合照">
            {{ detail.user.hasCoupleCover ? '已设置' : '未设置' }}
          </DescriptionsItem>
          <DescriptionsItem label="状态">
            <Tag :color="detail.user.disabledAt ? 'red' : 'blue'">
              {{ detail.user.disabledAt ? '已停用' : '正常' }}
            </Tag>
          </DescriptionsItem>
          <DescriptionsItem label="注册时间">
            {{ formatAdminTime(detail.user.createdAt) }}
          </DescriptionsItem>
          <DescriptionsItem label="资料更新">
            {{ formatAdminTime(detail.user.updatedAt) }}
          </DescriptionsItem>
          <DescriptionsItem label="最近活跃">
            {{ formatAdminTime(detail.activity.lastSeenAt) }}
          </DescriptionsItem>
          <DescriptionsItem label="登录会话">
            {{ detail.activity.activeSessions }} 个有效 / 共 {{ detail.activity.sessionCount }} 次
          </DescriptionsItem>
          <DescriptionsItem label="用户编号" :span="2">{{ detail.user.id }}</DescriptionsItem>
        </Descriptions>
        <Popconfirm
          :title="detail.user.disabledAt ? '恢复这个账号的登录？' : '封禁后该账号不能登录，数据会保留。'"
          @confirm="toggle"
        >
          <Button class="mt-4" :danger="!detail.user.disabledAt">
            {{ detail.user.disabledAt ? '解封' : '封禁' }}
          </Button>
        </Popconfirm>
      </Card>

      <Card class="mt-4" title="绑定关系">
        <template v-if="detail.couple">
          <Descriptions :column="2">
            <DescriptionsItem label="另一半">
              <Button type="link" @click="router.push(`/users/${detail.couple.partnerId}`)">
                {{ detail.couple.partnerNickname }}
              </Button>
            </DescriptionsItem>
            <DescriptionsItem label="手机号">{{ detail.couple.partnerPhone }}</DescriptionsItem>
            <DescriptionsItem label="对方状态">
              {{ detail.couple.partnerDisabled ? '已停用' : '正常' }}
            </DescriptionsItem>
            <DescriptionsItem label="在一起">
              {{ detail.couple.togetherDate || '未设置' }}
            </DescriptionsItem>
            <DescriptionsItem label="相爱天数">
              {{ detail.couple.lovingDays ?? '—' }}
            </DescriptionsItem>
            <DescriptionsItem label="绑定时间">
              {{ formatAdminTime(detail.couple.createdAt) }}
            </DescriptionsItem>
          </Descriptions>
        </template>
        <Empty v-else description="当前没有进行中的绑定" />
      </Card>

      <Card class="mt-4" title="内容概况">
        <Descriptions :column="3">
          <DescriptionsItem label="时光">{{ detail.content.media }}</DescriptionsItem>
          <DescriptionsItem label="其中邀约时光">{{ detail.content.outingMedia }}</DescriptionsItem>
          <DescriptionsItem label="情书">{{ detail.content.letters }}</DescriptionsItem>
          <DescriptionsItem label="其中时光胶囊">{{ detail.content.capsules }}</DescriptionsItem>
          <DescriptionsItem label="纪念日">{{ detail.content.anniversaries }}</DescriptionsItem>
          <DescriptionsItem label="邀约">
            待回应 {{ detail.outings.pending }} / 已约好 {{ detail.outings.accepted }} /
            下次再说 {{ detail.outings.declined }} / 已取消 {{ detail.outings.cancelled }}
          </DescriptionsItem>
        </Descriptions>
        <p class="mt-3" style="color: #857a78">不展示情书正文、时光说明和照片。</p>
      </Card>

      <Card class="mt-4" title="纪念日">
        <Table
          :columns="anniversaryColumns"
          :data-source="detail.anniversaries"
          :pagination="false"
          row-key="title"
        >
          <template #bodyCell="{ column, record }">
            <template v-if="column.key === 'anniversaryType'">
              {{ record.type === 'yearly' ? '每年' : '一次' }}
            </template>
            <template v-else-if="column.key === 'ownership'">
              {{ record.ownership === 'couple' ? '情侣' : '个人' }}
            </template>
          </template>
        </Table>
      </Card>

      <Card class="mt-4" title="去哪玩">
        <Table
          :columns="outingColumns"
          :data-source="detail.outings.recent"
          :pagination="false"
          row-key="id"
        >
          <template #bodyCell="{ column, record }">
            <template v-if="column.key === 'role'">
              {{ record.role === 'initiator' ? '发起' : '收到' }}
            </template>
            <template v-else-if="column.key === 'outingStatus'">
              {{ outingStatusText[record.status] || record.status }}
            </template>
            <template v-else-if="column.key === 'meet'">
              {{ formatAdminTime(record.meetAt) }}
            </template>
            <template v-else-if="column.key === 'time'">
              {{ formatAdminTime(record.createdAt) }}
            </template>
          </template>
        </Table>
      </Card>

      <Card class="mt-4" title="绑定申请">
        <Table
          :columns="bindColumns"
          :data-source="detail.binds"
          :pagination="false"
          row-key="id"
        >
          <template #bodyCell="{ column, record }">
            <template v-if="column.key === 'outgoing'">
              {{ record.outgoing ? '发出' : '收到' }}
            </template>
            <template v-else-if="column.key === 'bindStatus'">
              {{ bindStatusText[record.status] || record.status }}
            </template>
            <template v-else-if="column.key === 'time'">
              {{ formatAdminTime(record.createdAt) }}
            </template>
            <template v-else-if="column.key === 'resolved'">
              {{ formatAdminTime(record.resolvedAt) }}
            </template>
          </template>
        </Table>
      </Card>

      <Card class="mt-4" title="解绑">
        <Table
          :columns="unbindColumns"
          :data-source="detail.unbindings"
          :pagination="false"
          row-key="id"
        >
          <template #bodyCell="{ column, record }">
            <template v-if="column.key === 'requested'">
              {{ record.requestedByUser ? '本人发起' : '对方发起' }}
            </template>
            <template v-else-if="column.key === 'unbindStatus'">
              {{ unbindStatusText[record.status] || record.status }}
            </template>
            <template v-else-if="column.key === 'time'">
              {{ formatAdminTime(record.createdAt) }}
            </template>
            <template v-else-if="column.key === 'resolved'">
              {{ formatAdminTime(record.resolvedAt) }}
            </template>
          </template>
        </Table>
      </Card>

      <Card class="mt-4" title="后台操作">
        <Table
          :columns="auditColumns"
          :data-source="detail.audits"
          :pagination="false"
          row-key="createdAt"
        >
          <template #bodyCell="{ column, record }">
            <template v-if="column.key === 'time'">
              {{ formatAdminTime(record.createdAt) }}
            </template>
          </template>
        </Table>
      </Card>
    </template>
  </div>
</template>
