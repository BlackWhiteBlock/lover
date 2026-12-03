<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Button, Input, Space, Table } from 'ant-design-vue';

import { listFeedback, type FeedbackTicket } from '#/api/lover';

const items = ref<FeedbackTicket[]>([]);
const keyword = ref('');
const loading = ref(false);

const columns = [
  { dataIndex: 'createdAt', key: 'time', title: '时间', width: 180 },
  { dataIndex: 'source', key: 'source', title: '来源', width: 90 },
  { dataIndex: 'name', key: 'name', title: '称呼', width: 120 },
  { dataIndex: 'contact', key: 'contact', title: '邮箱或手机', width: 200 },
  { dataIndex: 'message', key: 'message', title: '想说的话' },
];

function sourceLabel(value: string) {
  return value === 'app' ? 'App' : '官网';
}

function show(value: string) {
  return value.trim() || '—';
}

function when(value: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return date.toLocaleString('zh-CN', { hour12: false, timeZone: 'Asia/Shanghai' });
}

async function load() {
  loading.value = true;
  try {
    items.value = (await listFeedback(keyword.value.trim() || undefined)).items;
  } finally {
    loading.value = false;
  }
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <p class="hint">官网「如果你有好的想法」寄出的内容会出现在这里。可以按称呼、邮箱、手机或正文里的字查询。</p>
    <Space class="mb-4">
      <Input
        v-model:value="keyword"
        allow-clear
        placeholder="称呼、邮箱、手机或想说的话"
        style="width: 280px"
        @press-enter="load"
      />
      <Button type="primary" :loading="loading" @click="load">查询</Button>
    </Space>
    <Table
      :columns="columns"
      :data-source="items"
      :loading="loading"
      :locale="{ emptyText: '还没有工单' }"
      :pagination="false"
      row-key="id"
    >
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'time'">{{ when(record.createdAt) }}</template>
        <template v-else-if="column.key === 'source'">{{ sourceLabel(record.source) }}</template>
        <template v-else-if="column.key === 'name'">{{ show(record.name) }}</template>
        <template v-else-if="column.key === 'contact'">{{ show(record.contact) }}</template>
        <template v-else-if="column.key === 'message'"><span class="message">{{ record.message }}</span></template>
      </template>
    </Table>
  </div>
</template>

<style scoped>
.hint {
  margin-bottom: 16px;
  color: hsl(var(--muted-foreground));
  line-height: 1.6;
}

.message {
  white-space: pre-wrap;
  word-break: break-word;
}
</style>
