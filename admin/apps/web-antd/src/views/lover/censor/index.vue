<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Button, Image, Modal, Select, Space, Table, Tag, message } from 'ant-design-vue';

import {
  dismissCensorRecord,
  getCensorRecord,
  listCensorRecords,
  takedownCensorRecord,
  type CensorRecord,
  type CensorView,
} from '#/api/lover';

const items = ref<CensorRecord[]>([]);
const view = ref<CensorView>('pending');
const loading = ref(false);
const savingId = ref('');
const detailOpen = ref(false);
const detailText = ref('');

const viewOptions = [
  { label: '待处理', value: 'pending' },
  { label: '违规', value: 'block' },
  { label: '疑似', value: 'review' },
  { label: '通过', value: 'pass' },
  { label: '已下架', value: 'taken_down' },
  { label: '误报', value: 'dismissed' },
  { label: '全部', value: 'all' },
];

const columns = [
  { key: 'time', title: '时间', width: 180 },
  { key: 'preview', title: '图片', width: 96 },
  { key: 'suggestion', title: '结论', width: 90 },
  { key: 'scenes', title: '类型', width: 220 },
  { key: 'usages', title: '用在', width: 140 },
  { key: 'owner', title: '用户', width: 160 },
  { key: 'qiniu', title: '七牛禁用', width: 100 },
  { key: 'status', title: '处理', width: 100 },
  { key: 'actions', title: '操作', width: 220 },
];

const suggestionLabel: Record<string, string> = {
  block: '违规',
  error: '审核失败',
  pass: '通过',
  review: '疑似',
  unknown: '未识别',
};

const suggestionColor: Record<string, string> = {
  block: 'red',
  error: 'orange',
  pass: 'green',
  review: 'gold',
  unknown: 'default',
};

const sceneLabel: Record<string, string> = {
  politician: '敏感人物',
  pulp: '涉黄',
  terror: '暴恐',
};

const usageLabel: Record<string, string> = {
  anniversary: '纪念日',
  avatar: '头像',
  couple_cover: '情侣合照',
  timeline: '时光',
};

const handleLabel: Record<string, string> = {
  dismissed: '误报',
  pending: '待处理',
  recorded: '已记录',
  taken_down: '已下架',
};

function when(value: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return date.toLocaleString('zh-CN', { hour12: false, timeZone: 'Asia/Shanghai' });
}

function scenesOf(row: CensorRecord) {
  return row.scenes
    .filter((scene) => scene.suggestion && scene.suggestion !== 'pass')
    .map((scene) => `${sceneLabel[scene.scene] ?? scene.scene} ${suggestionLabel[scene.suggestion] ?? scene.suggestion}`)
    .join('、') || '—';
}

function usagesOf(row: CensorRecord) {
  if (!row.usages.length) return row.assetId ? '未引用' : '未对上文件';
  return row.usages.map((item) => usageLabel[item] ?? item).join('、');
}

function ownerOf(row: CensorRecord) {
  return row.ownerNickname || row.ownerPhone || '—';
}

async function load() {
  loading.value = true;
  try {
    items.value = (await listCensorRecords(view.value)).items;
  } finally {
    loading.value = false;
  }
}

async function takedown(row: CensorRecord) {
  savingId.value = row.id;
  try {
    await takedownCensorRecord(row.id);
    message.success('已从 App 下架');
    await load();
  } catch {
    // 请求拦截器已经提示失败原因。
  } finally {
    savingId.value = '';
  }
}

async function dismiss(row: CensorRecord) {
  savingId.value = row.id;
  try {
    await dismissCensorRecord(row.id);
    message.success('已标为误报');
    await load();
  } catch {
    // 请求拦截器已经提示失败原因。
  } finally {
    savingId.value = '';
  }
}

async function openDetail(row: CensorRecord) {
  const detail = await getCensorRecord(row.id);
  detailText.value = JSON.stringify(detail.raw ?? {}, null, 2);
  detailOpen.value = true;
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <p class="mb-4 text-sm text-gray-500">
      这里是七牛云增量审核回调。待处理里是违规和疑似，确认后图片不再出现在 App 里。误报会保留图片。
    </p>
    <Space class="mb-4">
      <Select v-model:value="view" :options="viewOptions" style="width: 140px" @change="load" />
      <Button type="primary" :loading="loading" @click="load">刷新</Button>
    </Space>
    <Table
      :columns="columns"
      :data-source="items"
      :loading="loading"
      :locale="{ emptyText: '还没有审核记录' }"
      :pagination="false"
      row-key="id"
    >
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'time'">{{ when(record.createdAt) }}</template>
        <template v-else-if="column.key === 'preview'">
          <Image v-if="record.previewUrl" :src="record.previewUrl" :width="64" />
          <span v-else>—</span>
        </template>
        <template v-else-if="column.key === 'suggestion'">
          <Tag :color="suggestionColor[record.suggestion] || 'default'">
            {{ suggestionLabel[record.suggestion] || record.suggestion }}
          </Tag>
        </template>
        <template v-else-if="column.key === 'scenes'">{{ scenesOf(record as CensorRecord) }}</template>
        <template v-else-if="column.key === 'usages'">{{ usagesOf(record as CensorRecord) }}</template>
        <template v-else-if="column.key === 'owner'">{{ ownerOf(record as CensorRecord) }}</template>
        <template v-else-if="column.key === 'qiniu'">{{ record.disabledByQiniu ? '已禁用' : '未禁用' }}</template>
        <template v-else-if="column.key === 'status'">{{ handleLabel[record.handleStatus] || record.handleStatus }}</template>
        <template v-else-if="column.key === 'actions'">
          <Space>
            <Button type="link" @click="openDetail(record as CensorRecord)">详情</Button>
            <Button
              v-if="record.handleStatus === 'pending' && record.assetId"
              type="link"
              danger
              :disabled="savingId === record.id"
              @click="takedown(record as CensorRecord)"
            >
              下架
            </Button>
            <Button
              v-if="record.handleStatus === 'pending'"
              type="link"
              :disabled="savingId === record.id"
              @click="dismiss(record as CensorRecord)"
            >
              误报
            </Button>
          </Space>
        </template>
      </template>
    </Table>
    <Modal v-model:open="detailOpen" title="七牛云回调原文" :footer="null" width="720px">
      <pre class="max-h-[480px] overflow-auto text-xs">{{ detailText }}</pre>
    </Modal>
  </div>
</template>
