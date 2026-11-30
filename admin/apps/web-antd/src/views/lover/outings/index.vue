<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Select, Table } from 'ant-design-vue';

import { listOutings, type OutingInvite } from '#/api/lover';

const items = ref<OutingInvite[]>([]);
const status = ref<string | undefined>(undefined);

const columns = [
  { dataIndex: 'initiatorNickname', title: '发起人' },
  { dataIndex: 'recipientNickname', title: '对方' },
  { dataIndex: 'placeName', title: '地点' },
  { dataIndex: 'city', title: '城市' },
  { dataIndex: 'status', title: '状态' },
  { dataIndex: 'createdAt', title: '时间' },
];

const options = [
  { label: '全部', value: '' },
  { label: '等待回应', value: 'pending' },
  { label: '已接受', value: 'accepted' },
  { label: '已婉拒', value: 'declined' },
  { label: '已取消', value: 'cancelled' },
];

async function load() {
  const result = await listOutings({
    limit: 100,
    offset: 0,
    status: status.value || undefined,
  });
  items.value = result.items;
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <Select
      v-model:value="status"
      allow-clear
      class="mb-4"
      :options="options"
      placeholder="状态"
      style="width: 180px"
      @change="load"
    />
    <Table :columns="columns" :data-source="items" :pagination="false" row-key="id" />
  </div>
</template>
