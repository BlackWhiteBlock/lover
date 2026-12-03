<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Button, Input, message, Space, Table, Tag } from 'ant-design-vue';

import { listFeedback, updateFeedbackStatus, type FeedbackStatus, type FeedbackTicket } from '#/api/lover';

const items = ref<FeedbackTicket[]>([]);
const keyword = ref('');
const loading = ref(false);
const savingId = ref('');

const columns = [
  { dataIndex: 'createdAt', key: 'time', title: '时间', width: 180 },
  { dataIndex: 'source', key: 'source', title: '来源', width: 90 },
  { dataIndex: 'status', key: 'status', title: '状态', width: 160 },
  { dataIndex: 'name', key: 'name', title: '称呼', width: 120 },
  { dataIndex: 'contact', key: 'contact', title: '邮箱或手机', width: 180 },
  { dataIndex: 'message', key: 'message', title: '想说的话' },
  { key: 'actions', title: '操作', width: 220 },
];

const statusLabel: Record<FeedbackStatus, string> = {
  handled: '已处理',
  replied: '已处理 · 已反馈',
  seen: '已查看',
  unhandled: '未处理',
  unreplied: '已处理 · 未反馈',
  unseen: '未查看',
};

const statusColor: Record<FeedbackStatus, string> = {
  handled: 'gold',
  replied: 'green',
  seen: 'blue',
  unhandled: 'orange',
  unreplied: 'orange',
  unseen: 'default',
};

function nextActions(status: FeedbackStatus): { label: string; status: FeedbackStatus }[] {
  if (status === 'unseen') return [{ label: '已查看', status: 'seen' }];
  if (status === 'seen') {
    return [
      { label: '已处理', status: 'handled' },
      { label: '未处理', status: 'unhandled' },
    ];
  }
  if (status === 'unhandled') return [{ label: '已处理', status: 'handled' }];
  if (status === 'handled') {
    return [
      { label: '已反馈', status: 'replied' },
      { label: '未反馈', status: 'unreplied' },
    ];
  }
  if (status === 'unreplied') return [{ label: '已反馈', status: 'replied' }];
  return [{ label: '未反馈', status: 'unreplied' }];
}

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

async function changeStatus(row: FeedbackTicket, status: FeedbackStatus) {
  savingId.value = row.id;
  try {
    const saved = await updateFeedbackStatus(row.id, status);
    items.value = items.value.map((item) => (item.id === saved.id ? saved : item));
    message.success(`已标为${statusLabel[saved.status]}`);
  } catch {
    // 请求拦截器已经提示失败原因。
  } finally {
    savingId.value = '';
  }
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <p class="hint">
      新工单是未查看。标成已查看后，可以选择已处理或未处理；标成已处理后，再选择已反馈或未反馈。
    </p>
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
        <template v-else-if="column.key === 'status'">
          <Tag :color="statusColor[record.status as FeedbackStatus] || 'default'">
            {{ statusLabel[record.status as FeedbackStatus] || '未查看' }}
          </Tag>
        </template>
        <template v-else-if="column.key === 'actions'">
          <Space>
            <Button
              v-for="action in nextActions(record.status as FeedbackStatus)"
              :key="action.status"
              type="link"
              :disabled="savingId === record.id"
              @click="changeStatus(record as FeedbackTicket, action.status)"
            >
              {{ action.label }}
            </Button>
          </Space>
        </template>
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
