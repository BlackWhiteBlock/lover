<script lang="ts" setup>
import { onMounted, reactive, ref } from 'vue';

import {
  Button,
  Form,
  FormItem,
  Input,
  InputNumber,
  Modal,
  Space,
  Switch,
  Table,
  message,
} from 'ant-design-vue';

import {
  createPlaceCategory,
  deletePlaceCategory,
  listPlaceCategories,
  updatePlaceCategory,
  type OutingPlaceCategory,
} from '#/api/lover';

const items = ref<OutingPlaceCategory[]>([]);
const open = ref(false);
const editingId = ref('');
const form = reactive<OutingPlaceCategory>({
  active: true,
  name: '',
  sortOrder: 1,
});

const columns = [
  { dataIndex: 'name', title: '类型' },
  { dataIndex: 'sortOrder', title: '排序' },
  { dataIndex: 'active', key: 'active', title: '启用' },
  { key: 'action', title: '操作' },
];

async function load() {
  items.value = (await listPlaceCategories()).items;
}

function blank() {
  editingId.value = '';
  form.name = '';
  form.sortOrder = items.value.length + 1;
  form.active = true;
  open.value = true;
}

function edit(row: OutingPlaceCategory | Record<string, any>) {
  const category = row as OutingPlaceCategory;
  editingId.value = category.id || '';
  form.name = category.name;
  form.sortOrder = category.sortOrder;
  form.active = category.active;
  open.value = true;
}

async function save() {
  const body: OutingPlaceCategory = {
    active: form.active,
    name: form.name.trim(),
    sortOrder: form.sortOrder,
  };
  if (!body.name) {
    message.warning('请填写类型名称');
    return;
  }
  if (editingId.value) {
    await updatePlaceCategory(editingId.value, body);
  } else {
    await createPlaceCategory(body);
  }
  message.success('已保存');
  open.value = false;
  await load();
}

async function remove(row: OutingPlaceCategory | Record<string, any>) {
  const category = row as OutingPlaceCategory;
  if (!category.id) return;
  await deletePlaceCategory(category.id);
  message.success('已删除');
  await load();
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <p class="hint">启用的类型会出现在 App 去哪玩的筛选里。改名后，使用这个类型的地点会一起改。已有地点使用的类型不能删除，可以先停用。</p>
    <Button class="mb-4" type="primary" @click="blank">新增类型</Button>
    <Table :columns="columns" :data-source="items" :pagination="false" row-key="id">
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'active'">{{ record.active ? '是' : '否' }}</template>
        <template v-else-if="column.key === 'action'">
          <Space>
            <Button type="link" @click="edit(record)">编辑</Button>
            <Button danger type="link" @click="remove(record)">删除</Button>
          </Space>
        </template>
      </template>
    </Table>
    <Modal v-model:open="open" title="景点类型" @ok="save">
      <Form layout="vertical">
        <FormItem label="名称"><Input v-model:value="form.name" /></FormItem>
        <FormItem label="排序"><InputNumber v-model:value="form.sortOrder" :min="0" /></FormItem>
        <FormItem label="启用"><Switch v-model:checked="form.active" /></FormItem>
      </Form>
    </Modal>
  </div>
</template>

<style scoped>
.hint {
  margin: 0 0 16px;
  color: #857a78;
  font-size: 13px;
  line-height: 1.6;
}
</style>
