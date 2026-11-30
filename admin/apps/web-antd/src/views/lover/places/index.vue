<script lang="ts" setup>
import { computed, onMounted, reactive, ref } from 'vue';

import {
  Button,
  Form,
  FormItem,
  Image,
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
  createPlace,
  deletePlace,
  listOutingCities,
  listPlaceCategories,
  listPlaces,
  updatePlace,
  uploadPlaceImage,
  type OutingCity,
  type OutingPlace,
  type OutingPlaceCategory,
} from '#/api/lover';

const items = ref<OutingPlace[]>([]);
const open = ref(false);
const editingId = ref('');
const currentImage = ref('');
const previewUrl = ref('');
const picked = ref<File | null>(null);
const fileInput = ref<HTMLInputElement | null>(null);
const cities = ref<OutingCity[]>([]);
const categories = ref<OutingPlaceCategory[]>([]);
const form = reactive<OutingPlace>({
  active: true,
  address: '',
  area: '',
  blurb: '',
  category: '经典必游',
  city: '南京',
  name: '',
  sortOrder: 1,
});

const cityOptions = computed(() =>
  cities.value.map((item) => ({ label: item.city, value: item.city })),
);
const areaOptions = computed(() => {
  const found = cities.value.find((item) => item.city === form.city);
  return (found?.areas ?? []).map((area) => ({ label: area, value: area }));
});
const categoryOptions = computed(() => {
  const names = categories.value.filter((item) => item.active).map((item) => item.name);
  if (form.category && !names.includes(form.category)) names.unshift(form.category);
  return names.map((item) => ({ label: item, value: item }));
});

const columns = [
  { key: 'image', title: '当前背景', width: 112 },
  { dataIndex: 'city', title: '城市' },
  { dataIndex: 'name', title: '地点' },
  { dataIndex: 'category', title: '类型' },
  { dataIndex: 'area', title: '区域' },
  { dataIndex: 'address', title: '地址' },
  { dataIndex: 'blurb', title: '一句话' },
  { dataIndex: 'sortOrder', title: '排序' },
  { dataIndex: 'active', key: 'active', title: '上架' },
  { key: 'action', title: '操作' },
];

async function load() {
  const [placePage, cityPage, categoryPage] = await Promise.all([
    listPlaces(),
    listOutingCities(),
    listPlaceCategories(),
  ]);
  items.value = placePage.items;
  cities.value = cityPage.cities;
  categories.value = categoryPage.items;
}

function onCityChange(city: string) {
  const areas = cities.value.find((item) => item.city === city)?.areas ?? [];
  if (!areas.includes(form.area)) form.area = '';
}

function resetImage() {
  if (previewUrl.value) URL.revokeObjectURL(previewUrl.value);
  previewUrl.value = '';
  picked.value = null;
  currentImage.value = '';
  if (fileInput.value) fileInput.value.value = '';
}

function blank() {
  editingId.value = '';
  form.city = cities.value[0]?.city || '南京';
  form.name = '';
  form.area = '';
  form.address = '';
  form.category = categories.value.find((item) => item.active)?.name || '';
  form.blurb = '';
  form.sortOrder = items.value.length + 1;
  form.active = true;
  resetImage();
  open.value = true;
}

function edit(row: OutingPlace | Record<string, any>) {
  const place = row as OutingPlace;
  editingId.value = place.id || '';
  form.city = place.city;
  form.name = place.name;
  form.area = place.area;
  form.address = place.address || '';
  form.category = place.category || categories.value.find((item) => item.active)?.name || '';
  form.blurb = place.blurb;
  form.sortOrder = place.sortOrder;
  form.active = place.active;
  resetImage();
  currentImage.value = place.imageUrl || '';
  open.value = true;
}

function onFile(event: Event) {
  const input = event.target as HTMLInputElement;
  const file = input.files?.[0];
  if (!file) return;
  if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) {
    message.warning('请上传 JPG、PNG 或 WebP');
    input.value = '';
    return;
  }
  if (file.size > 5 * 1024 * 1024) {
    message.warning('背景图不能超过 5MB');
    input.value = '';
    return;
  }
  if (previewUrl.value) URL.revokeObjectURL(previewUrl.value);
  picked.value = file;
  previewUrl.value = URL.createObjectURL(file);
}

async function save() {
  const body: OutingPlace = {
    active: form.active,
    address: form.address?.trim() || '',
    area: form.area,
    category: form.category,
    blurb: form.blurb,
    city: form.city,
    name: form.name,
    sortOrder: form.sortOrder,
  };
  let id = editingId.value;
  if (id) {
    await updatePlace(id, body);
  } else {
    const created = await createPlace(body);
    id = created.id || '';
    editingId.value = id;
  }
  if (picked.value && id) {
    const uploaded = await uploadPlaceImage(id, picked.value);
    currentImage.value = uploaded.imageUrl;
    if (previewUrl.value) URL.revokeObjectURL(previewUrl.value);
    previewUrl.value = '';
    picked.value = null;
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
        <template v-if="column.key === 'image'">
          <Image
            v-if="record.imageUrl"
            :preview="{ src: record.imageUrl }"
            :src="record.imageUrl"
            alt="当前背景"
            class="place-thumb"
          />
          <span v-else class="text-xs text-stone-400">未上传</span>
        </template>
        <template v-else-if="column.key === 'active'">{{ record.active ? '是' : '否' }}</template>
        <template v-else-if="column.key === 'action'">
          <Space>
            <Button type="link" @click="edit(record)">编辑</Button>
            <Button danger type="link" @click="remove(record)">删除</Button>
          </Space>
        </template>
      </template>
    </Table>
    <Modal v-model:open="open" :width="640" title="地点" @ok="save">
      <Form layout="vertical">
        <FormItem label="城市">
          <Select
            v-model:value="form.city"
            :options="cityOptions"
            style="width: 100%"
            @change="onCityChange"
          />
        </FormItem>
        <FormItem label="地点"><Input v-model:value="form.name" /></FormItem>
        <FormItem label="类型">
          <Select v-model:value="form.category" :options="categoryOptions" style="width: 100%" />
        </FormItem>
        <FormItem label="区域">
          <Select
            v-model:value="form.area"
            :options="areaOptions"
            placeholder="选择区域"
            style="width: 100%"
          />
        </FormItem>
        <FormItem label="地址">
          <Input v-model:value="form.address" placeholder="例如：玄武巷 1 号" />
        </FormItem>
        <FormItem label="一句话"><Input v-model:value="form.blurb" /></FormItem>
        <FormItem label="排序"><InputNumber v-model:value="form.sortOrder" :min="0" /></FormItem>
        <FormItem label="上架"><Switch v-model:checked="form.active" /></FormItem>
        <FormItem label="卡片背景">
          <p class="spec">
            这张图是抽到该地点时卡片的背景，地点名、一句话、区域和地址会叠在图的下半部分。
          </p>
          <p class="spec">推荐规格：横图 16:9，1600×900 或 1920×1080。JPG、PNG 或 WebP，建议不超过 2MB，最大 5MB。画面主体放在中间偏上，下半部分会压一层深色。</p>
          <p class="spec">下面是这个地点当前正在使用的背景。未上传时，App 只用一张通用底图。保存新图后，两端下次打开都会换成新图。</p>
          <Image
            v-if="previewUrl || currentImage"
            :preview="{ src: previewUrl || currentImage }"
            :src="previewUrl || currentImage"
            alt="当前背景"
            class="place-preview"
          />
          <input
            ref="fileInput"
            accept="image/jpeg,image/png,image/webp"
            type="file"
            @change="onFile"
          />
        </FormItem>
      </Form>
    </Modal>
  </div>
</template>

<style scoped>
.spec {
  margin: 0 0 8px;
  color: #857a78;
  font-size: 13px;
  line-height: 1.6;
}

:deep(.place-thumb),
:deep(.place-preview) {
  display: block;
  background: #f6eee9;
  cursor: zoom-in;
}

:deep(.place-thumb .ant-image-img),
:deep(.place-preview .ant-image-img) {
  display: block;
  object-fit: cover;
}

:deep(.place-thumb .ant-image-img) {
  width: 96px;
  height: 54px;
  border-radius: 8px;
}

:deep(.place-preview) {
  margin-bottom: 12px;
}

:deep(.place-preview .ant-image-img) {
  width: 100%;
  max-width: 480px;
  height: 180px;
  border-radius: 16px;
}
</style>
