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
  createPlace,
  deletePlace,
  listPlaces,
  updatePlace,
  type OutingPlace,
} from '#/api/lover';

const items = ref<OutingPlace[]>([]);
const open = ref(false);
const editingId = ref('');
const form = reactive<OutingPlace>({
  active: true,
  area: '',
  blurb: '',
  city: '南京',
  name: '',
  sortOrder: 1,
});

const columns = [
  { dataIndex: 'city', title: '城市' },
  { dataIndex: 'name', title: '地点' },
  { dataIndex: 'area', title: '区域' },
  { dataIndex: 'blurb', title: '一句话' },
  { dataIndex: 'sortOrder', title: '排序' },
  { dataIndex: 'active', key: 'active', title: '上架' },
  { key: 'action', title: '操作' },
];

async function load() {
  items.value = (await listPlaces()).items;
}

function blank() {
  editingId.value = '';
  form.city = '南京';
  form.name = '';
  form.area = '';
  form.blurb = '';
  form.sortOrder = items.value.length + 1;
  form.active = true;
  open.value = true;
}

function edit(row: OutingPlace | Record<string, any>) {
  const place = row as OutingPlace;
  editingId.value = place.id || '';
  form.city = place.city;
  form.name = place.name;
  form.area = place.area;
  form.blurb = place.blurb;
  form.sortOrder = place.sortOrder;
  form.active = place.active;
  open.value = true;
}

async function save() {
  const body = { ...form };
  if (editingId.value) {
    await updatePlace(editingId.value, body);
  } else {
    await createPlace(body);
  }
  message.success('已保存');
  open.value = false;
  await load();
}

async function remove(row: OutingPlace | Record<string, any>) {
  const place = row as OutingPlace;
  if (!place.id) return;
  await deletePlace(place.id);
  message.success('已删除');
  await load();
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <Button class="mb-4" type="primary" @click="blank">新增地点</Button>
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
    <Modal v-model:open="open" title="地点" @ok="save">
      <Form layout="vertical">
        <FormItem label="城市"><Input v-model:value="form.city" /></FormItem>
        <FormItem label="地点"><Input v-model:value="form.name" /></FormItem>
        <FormItem label="区域"><Input v-model:value="form.area" /></FormItem>
        <FormItem label="一句话"><Input v-model:value="form.blurb" /></FormItem>
        <FormItem label="排序"><InputNumber v-model:value="form.sortOrder" :min="0" /></FormItem>
        <FormItem label="上架"><Switch v-model:checked="form.active" /></FormItem>
      </Form>
    </Modal>
  </div>
</template>
