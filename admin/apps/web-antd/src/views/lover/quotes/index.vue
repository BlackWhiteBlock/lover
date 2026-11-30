<script lang="ts" setup>
import { onMounted, reactive, ref } from 'vue';

import {
  Button,
  Form,
  FormItem,
  Input,
  InputNumber,
  Modal,
  Select,
  Space,
  Switch,
  Table,
  message,
} from 'ant-design-vue';

import {
  createQuote,
  deleteQuote,
  listQuotes,
  updateQuote,
  type DailyQuote,
} from '#/api/lover';

const items = ref<DailyQuote[]>([]);
const open = ref(false);
const editingId = ref<number | string | null>(null);
const form = reactive({
  active: true,
  audience: 'couple' as DailyQuote['audience'],
  author: '',
  body: '',
  sortOrder: 1,
});

const columns = [
  { dataIndex: 'body', title: '正文' },
  { dataIndex: 'author', title: '作者' },
  { dataIndex: 'audience', title: '受众', key: 'audience' },
  { dataIndex: 'sortOrder', title: '排序' },
  { dataIndex: 'active', key: 'active', title: '启用' },
  { key: 'action', title: '操作' },
];

const audiences = [
  { label: '情侣', value: 'couple' },
  { label: '独自', value: 'solo' },
  { label: '两者', value: 'both' },
];

function audienceLabel(value: string) {
  return audiences.find((item) => item.value === value)?.label || value;
}

async function load() {
  items.value = (await listQuotes()).items;
}

function blank() {
  editingId.value = null;
  form.body = '';
  form.author = '';
  form.audience = 'couple';
  form.sortOrder = items.value.length + 1;
  form.active = true;
  open.value = true;
}

function edit(row: DailyQuote | Record<string, any>) {
  const quote = row as DailyQuote;
  editingId.value = quote.id ?? null;
  form.body = quote.body;
  form.author = quote.author || '';
  form.audience = quote.audience;
  form.sortOrder = quote.sortOrder;
  form.active = quote.active;
  open.value = true;
}

async function save() {
  const body: DailyQuote = {
    ...form,
    author: form.author?.trim() ? form.author.trim() : null,
  };
  if (editingId.value) {
    await updateQuote(editingId.value, body);
  } else {
    await createQuote(body);
  }
  message.success('已保存');
  open.value = false;
  await load();
}

async function remove(row: DailyQuote | Record<string, any>) {
  const quote = row as DailyQuote;
  if (!quote.id) return;
  await deleteQuote(quote.id);
  message.success('已删除');
  await load();
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <Button class="mb-4" type="primary" @click="blank">新增一句</Button>
    <Table :columns="columns" :data-source="items" :pagination="false" row-key="id">
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'audience'">{{ audienceLabel(record.audience) }}</template>
        <template v-else-if="column.key === 'active'">{{ record.active ? '是' : '否' }}</template>
        <template v-else-if="column.key === 'action'">
          <Space>
            <Button type="link" @click="edit(record)">编辑</Button>
            <Button danger type="link" @click="remove(record)">删除</Button>
          </Space>
        </template>
      </template>
    </Table>
    <Modal v-model:open="open" title="每日一句" @ok="save">
      <Form layout="vertical">
        <FormItem label="正文"><Input v-model:value="form.body" /></FormItem>
        <FormItem label="作者"><Input v-model:value="form.author" /></FormItem>
        <FormItem label="受众">
          <Select v-model:value="form.audience" :options="audiences" />
        </FormItem>
        <FormItem label="排序"><InputNumber v-model:value="form.sortOrder" :min="0" /></FormItem>
        <FormItem label="启用"><Switch v-model:checked="form.active" /></FormItem>
      </Form>
    </Modal>
  </div>
</template>
