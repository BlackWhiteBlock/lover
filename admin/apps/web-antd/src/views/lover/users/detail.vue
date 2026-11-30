<script lang="ts" setup>
import { onMounted, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';

import { Button, Card, Descriptions, DescriptionsItem, Popconfirm, Table, message } from 'ant-design-vue';

import { disableUser, enableUser, getUser, type AdminUserDetail } from '#/api/lover';

const route = useRoute();
const router = useRouter();
const detail = ref<AdminUserDetail | null>(null);

const bindColumns = [
  { dataIndex: 'requesterNickname', title: '发起人' },
  { dataIndex: 'requesterPhone', title: '发起手机号' },
  { dataIndex: 'targetNickname', title: '对方' },
  { dataIndex: 'targetPhone', title: '对方手机号' },
  { dataIndex: 'createdAt', title: '时间' },
];

async function load() {
  detail.value = await getUser(String(route.params.id));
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
</script>

<template>
  <div v-if="detail" class="p-4">
    <Button class="mb-4" @click="router.push('/users')">返回</Button>
    <Card title="资料">
      <Descriptions :column="2">
        <DescriptionsItem label="手机号">{{ detail.user.phone }}</DescriptionsItem>
        <DescriptionsItem label="昵称">{{ detail.user.nickname }}</DescriptionsItem>
        <DescriptionsItem label="性别">{{ detail.user.gender || '未填' }}</DescriptionsItem>
        <DescriptionsItem label="生日">{{ detail.user.birthday || '未填' }}</DescriptionsItem>
        <DescriptionsItem label="注册时间">{{ detail.user.createdAt }}</DescriptionsItem>
        <DescriptionsItem label="状态">
          {{ detail.user.disabledAt ? '已停用' : '正常' }}
        </DescriptionsItem>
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
    <Card class="mt-4" title="绑定">
      <template v-if="detail.couple">
        <Descriptions :column="2">
          <DescriptionsItem label="另一半">{{ detail.couple.partnerNickname }}</DescriptionsItem>
          <DescriptionsItem label="手机号">{{ detail.couple.partnerPhone }}</DescriptionsItem>
          <DescriptionsItem label="在一起">{{ detail.couple.togetherDate || '未设置' }}</DescriptionsItem>
          <DescriptionsItem label="相爱天数">{{ detail.couple.lovingDays ?? '—' }}</DescriptionsItem>
        </Descriptions>
      </template>
      <template v-else>当前没有进行中的绑定。</template>
    </Card>
    <Card class="mt-4" title="数量">
      <Descriptions :column="3">
        <DescriptionsItem label="时光">{{ detail.counts.media }}</DescriptionsItem>
        <DescriptionsItem label="情书">{{ detail.counts.letters }}</DescriptionsItem>
        <DescriptionsItem label="纪念日">{{ detail.counts.anniversaries }}</DescriptionsItem>
      </Descriptions>
    </Card>
    <Card class="mt-4" title="待回应的绑定申请">
      <Table
        :columns="bindColumns"
        :data-source="detail.pendingBinds"
        :pagination="false"
        row-key="id"
      />
    </Card>
  </div>
</template>
