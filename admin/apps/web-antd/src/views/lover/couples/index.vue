<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Table, Tabs, TabPane } from 'ant-design-vue';

import {
  listCoupleBinds,
  listCoupleLinks,
  type CoupleBind,
  type CoupleLink,
} from '#/api/lover';

const active = ref<CoupleLink[]>([]);
const ended = ref<CoupleLink[]>([]);
const binds = ref<CoupleBind[]>([]);

const linkColumns = [
  { dataIndex: 'userANickname', title: '用户 A' },
  { dataIndex: 'userAPhone', title: '手机号 A' },
  { dataIndex: 'userBNickname', title: '用户 B' },
  { dataIndex: 'userBPhone', title: '手机号 B' },
  { dataIndex: 'togetherDate', title: '在一起' },
  { dataIndex: 'createdAt', title: '建立时间' },
  { dataIndex: 'endedAt', title: '结束时间' },
];

const bindColumns = [
  { dataIndex: 'requesterNickname', title: '发起人' },
  { dataIndex: 'requesterPhone', title: '发起手机号' },
  { dataIndex: 'targetNickname', title: '对方' },
  { dataIndex: 'targetPhone', title: '对方手机号' },
  { dataIndex: 'status', title: '状态' },
  { dataIndex: 'createdAt', title: '时间' },
];

onMounted(async () => {
  const [activePage, endedPage, bindPage] = await Promise.all([
    listCoupleLinks({ limit: 100, offset: 0, status: 'active' }),
    listCoupleLinks({ limit: 100, offset: 0, status: 'ended' }),
    listCoupleBinds({ limit: 100, offset: 0 }),
  ]);
  active.value = activePage.items;
  ended.value = endedPage.items;
  binds.value = bindPage.items;
});
</script>

<template>
  <div class="p-4">
    <Tabs>
      <TabPane key="active" tab="绑定中">
        <Table :columns="linkColumns" :data-source="active" :pagination="false" row-key="id" />
      </TabPane>
      <TabPane key="ended" tab="已结束">
        <Table :columns="linkColumns" :data-source="ended" :pagination="false" row-key="id" />
      </TabPane>
      <TabPane key="binds" tab="待回应申请">
        <Table :columns="bindColumns" :data-source="binds" :pagination="false" row-key="id" />
      </TabPane>
    </Tabs>
  </div>
</template>
