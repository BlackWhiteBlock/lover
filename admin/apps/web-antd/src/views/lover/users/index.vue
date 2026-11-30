<script lang="ts" setup>
import { onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';

import { Button, Input, Space, Table, Tag } from 'ant-design-vue';

import { listUsers, type AdminUser } from '#/api/lover';

const router = useRouter();
const loading = ref(false);
const items = ref<AdminUser[]>([]);
const total = ref(0);
const query = reactive({ q: '', page: 1, pageSize: 20 });

const columns = [
  { dataIndex: 'phone', title: '手机号' },
  { dataIndex: 'nickname', title: '昵称' },
  { dataIndex: 'partnerNickname', title: '另一半' },
  { dataIndex: 'linked', title: '绑定', key: 'linked' },
  { dataIndex: 'disabledAt', title: '状态', key: 'status' },
  { dataIndex: 'createdAt', title: '注册时间' },
  { key: 'action', title: '操作' },
];

async function load() {
  loading.value = true;
  try {
    const result = await listUsers({
      limit: query.pageSize,
      offset: (query.page - 1) * query.pageSize,
      q: query.q || undefined,
    });
    items.value = result.items;
    total.value = result.total;
  } finally {
    loading.value = false;
  }
}

function search() {
  query.page = 1;
  void load();
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <Space class="mb-4">
      <Input
        v-model:value="query.q"
        allow-clear
        placeholder="手机号或昵称"
        style="width: 240px"
        @press-enter="search"
      />
      <Button type="primary" @click="search">搜索</Button>
    </Space>
    <Table
      :columns="columns"
      :data-source="items"
      :loading="loading"
      :pagination="{
        current: query.page,
        pageSize: query.pageSize,
        total,
        showSizeChanger: false,
      }"
      row-key="id"
      @change="
        (pager) => {
          query.page = pager.current || 1;
          load();
        }
      "
    >
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'linked'">
          <Tag :color="record.linked ? 'green' : 'default'">
            {{ record.linked ? '已绑定' : '未绑定' }}
          </Tag>
        </template>
        <template v-else-if="column.key === 'status'">
          <Tag :color="record.disabledAt ? 'red' : 'blue'">
            {{ record.disabledAt ? '已停用' : '正常' }}
          </Tag>
        </template>
        <template v-else-if="column.key === 'action'">
          <Button type="link" @click="router.push(`/users/${record.id}`)">详情</Button>
        </template>
      </template>
    </Table>
  </div>
</template>
