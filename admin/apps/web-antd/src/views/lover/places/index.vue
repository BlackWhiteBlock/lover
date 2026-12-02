<script lang="ts" setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';

import {
  Button,
  Form,
  FormItem,
  Image,
  Input,
  InputNumber,
  Textarea,
  Modal,
  Select,
  Space,
  Switch,
  Table,
  Tag,
  message,
} from 'ant-design-vue';

import {
  confirmPlaceImport,
  createPlace,
  deletePlace,
  downloadPlaceImportTemplate,
  listOutingCities,
  listPlaceCategories,
  listPlaces,
  previewPlaceImport,
  updatePlace,
  uploadPlaceImage,
  type OutingCity,
  type OutingPlace,
  type OutingPlaceCategory,
  type PlaceImportReport,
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
const importOpen = ref(false);
const importFile = ref<File | null>(null);
const importInput = ref<HTMLInputElement | null>(null);
const importReport = ref<PlaceImportReport | null>(null);
const importConfirmed = ref(false);
const importing = ref(false);
const form = reactive<OutingPlace>({
  active: true,
  address: '',
  area: '',
  blurb: '',
  note: '',
  category: '经典必游',
  city: '南京',
  name: '',
  sortOrder: 1,
});
const filters = reactive({
  area: undefined as string | undefined,
  category: undefined as string | undefined,
  city: undefined as string | undefined,
  name: '',
});
const page = ref(1);
const pageSize = ref(20);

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
const filterCityOptions = computed(() => {
  const names = new Set(cities.value.map((item) => item.city));
  for (const item of items.value) names.add(item.city);
  return [...names].map((city) => ({ label: city, value: city }));
});
const filterCategoryOptions = computed(() => {
  const names = categories.value.map((item) => item.name);
  for (const item of items.value) {
    if (item.category && !names.includes(item.category)) names.push(item.category);
  }
  return names.map((name) => ({ label: name, value: name }));
});
const filterAreaOptions = computed(() => {
  const names = new Set<string>();
  const city = filters.city;
  if (city) {
    for (const area of cities.value.find((item) => item.city === city)?.areas ?? []) names.add(area);
  } else {
    for (const item of cities.value) {
      for (const area of item.areas) names.add(area);
    }
  }
  for (const item of items.value) {
    if (item.area && (!city || item.city === city)) names.add(item.area);
  }
  return [...names].map((area) => ({ label: area, value: area }));
});
const filteredItems = computed(() => {
  const keyword = filters.name.trim().toLowerCase();
  return items.value.filter((item) => {
    if (filters.city && item.city !== filters.city) return false;
    if (filters.category && item.category !== filters.category) return false;
    if (filters.area && item.area !== filters.area) return false;
    if (keyword && !item.name.toLowerCase().includes(keyword)) return false;
    return true;
  });
});

const columns = [
  { key: 'image', title: '当前背景', width: 112 },
  { dataIndex: 'city', title: '城市' },
  { dataIndex: 'name', title: '地点' },
  { dataIndex: 'category', title: '类型' },
  { dataIndex: 'area', title: '区域' },
  { dataIndex: 'address', title: '地址' },
  { key: 'located', title: '坐标', width: 88 },
  { dataIndex: 'blurb', title: '一句话' },
  { key: 'note', title: '备注', width: 72 },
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

function onCityChange(city: unknown) {
  if (typeof city !== 'string') return;
  const areas = cities.value.find((item) => item.city === city)?.areas ?? [];
  if (!areas.includes(form.area)) form.area = '';
}

function onFilterCity() {
  if (filters.area && !filterAreaOptions.value.some((item) => item.value === filters.area)) {
    filters.area = undefined;
  }
}

function onTableChange(pager: { current?: number; pageSize?: number }) {
  if (pager.pageSize && pager.pageSize !== pageSize.value) {
    pageSize.value = pager.pageSize;
    page.value = 1;
    return;
  }
  page.value = pager.current || 1;
}

watch(
  () => [filters.area, filters.category, filters.city, filters.name] as const,
  () => {
    page.value = 1;
  },
);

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
  form.note = '';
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
  form.note = place.note || '';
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
    note: form.note?.trim() || '',
    city: form.city,
    name: form.name,
    sortOrder: form.sortOrder,
  };
  let id = editingId.value;
  const saved = id ? await updatePlace(id, body) : await createPlace(body);
  if (!id) {
    id = saved.id || '';
    editingId.value = id;
  }
  if (picked.value && id) {
    const uploaded = await uploadPlaceImage(id, picked.value);
    currentImage.value = uploaded.imageUrl;
    if (previewUrl.value) URL.revokeObjectURL(previewUrl.value);
    previewUrl.value = '';
    picked.value = null;
  }
  if ((body.address || '').trim() && saved.latitude == null) {
    message.warning('地点已保存，但这个地址没有查到坐标，按距离抽时不会出现');
  } else {
    message.success('已保存');
  }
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

function resetImport() {
  importFile.value = null;
  importReport.value = null;
  importConfirmed.value = false;
  if (importInput.value) importInput.value.value = '';
}

function openImport() {
  resetImport();
  importOpen.value = true;
}

function closeImport() {
  importOpen.value = false;
  resetImport();
}

async function downloadTemplate() {
  const blob = await downloadPlaceImportTemplate();
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = '地点导入模板.xlsx';
  link.click();
  URL.revokeObjectURL(url);
}

async function onImportFile(event: Event) {
  const input = event.target as HTMLInputElement;
  const file = input.files?.[0];
  if (!file) return;
  if (!file.name.toLowerCase().endsWith('.zip')) {
    message.warning('请上传 zip 压缩包');
    input.value = '';
    return;
  }
  importFile.value = file;
  importReport.value = null;
  importConfirmed.value = false;
  importing.value = true;
  try {
    importReport.value = await previewPlaceImport(file);
  } catch {
    importFile.value = null;
    if (importInput.value) importInput.value.value = '';
  } finally {
    importing.value = false;
  }
}

async function runImport() {
  if (!importFile.value || importing.value || importConfirmed.value) return;
  importing.value = true;
  try {
    importReport.value = await confirmPlaceImport(importFile.value);
    importConfirmed.value = true;
    const summary = importReport.value.summary;
    const saved = summary.created + summary.imageFailed;
    message.success(
      summary.imageFailed
        ? `已写入 ${saved} 个地点，其中 ${summary.imageFailed} 个图片没有传上去`
        : `已导入 ${saved} 个地点`,
    );
    await load();
  } finally {
    importing.value = false;
  }
}

function importStatusText(status: string) {
  if (status === 'create') return '将新增';
  if (status === 'skip') return '将跳过';
  if (status === 'created') return '已导入';
  if (status === 'image_failed') return '地点已导入，图片失败';
  return '失败';
}

function importStatusColor(status: string) {
  if (status === 'create' || status === 'created') return 'success';
  if (status === 'skip') return 'default';
  if (status === 'image_failed') return 'warning';
  return 'error';
}

const placePagination = computed(() => ({
  current: page.value,
  pageSize: pageSize.value,
  pageSizeOptions: ['10', '20', '50'],
  showSizeChanger: true,
  showTotal: (total: number) => `共 ${total} 个地点`,
}));

const importColumns = [
  { dataIndex: 'row', title: '行', width: 64 },
  { dataIndex: 'city', title: '城市' },
  { dataIndex: 'name', title: '地点' },
  { dataIndex: 'category', title: '类型' },
  { dataIndex: 'area', title: '区域' },
  { dataIndex: 'active', key: 'importActive', title: '上架', width: 72 },
  { key: 'importStatus', title: '结果', width: 180 },
  { dataIndex: 'message', title: '说明' },
];

onMounted(load);
</script>

<template>
  <div class="p-4">
    <Space class="mb-4">
      <Button type="primary" @click="blank">新增地点</Button>
      <Button @click="downloadTemplate">下载模板</Button>
      <Button @click="openImport">批量导入</Button>
    </Space>
    <Space class="mb-4" wrap>
      <Select
        v-model:value="filters.city"
        :options="filterCityOptions"
        allow-clear
        placeholder="全部城市"
        style="width: 140px"
        @change="onFilterCity"
      />
      <Select
        v-model:value="filters.category"
        :options="filterCategoryOptions"
        allow-clear
        placeholder="全部类型"
        style="width: 140px"
      />
      <Select
        v-model:value="filters.area"
        :options="filterAreaOptions"
        allow-clear
        placeholder="全部区域"
        style="width: 160px"
      />
      <Input
        v-model:value="filters.name"
        allow-clear
        placeholder="搜索地点名称"
        style="width: 200px"
      />
    </Space>
    <Table
      :columns="columns"
      :data-source="filteredItems"
      :pagination="placePagination"
      row-key="id"
      @change="onTableChange"
    >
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
        <template v-else-if="column.key === 'located'">{{ record.latitude != null && record.longitude != null ? '已定位' : '未定位' }}</template>
        <template v-else-if="column.key === 'note'">{{ record.note ? '有' : '—' }}</template>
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
          <Input v-model:value="form.address" placeholder="例如：长江路 292 号" />
          <p class="spec">保存时用城市、区域和这段地址向天地图查询坐标，不用手填经纬度。请写到路和门牌。查不到时地点仍可抽取，但不会出现在按距离的结果里。</p>
        </FormItem>
        <FormItem label="一句话"><Input v-model:value="form.blurb" /></FormItem>
        <FormItem label="备注">
          <Textarea
            v-model:value="form.note"
            :auto-size="{ minRows: 3, maxRows: 6 }"
            :maxlength="1000"
            placeholder="门票、闭园、预约这些注意事项。没有就留空。"
          />
        </FormItem>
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
    <Modal
      v-model:open="importOpen"
      :confirm-loading="importing"
      :footer="null"
      :width="960"
      title="批量导入"
      @cancel="closeImport"
    >
      <p class="spec">
        把「地点.xlsx」和 images 文件夹打成一个 zip。图片文件名用排序序号加地点名，例如 01_中山陵.jpg，序号要和这一行的排序一致，一位数前面补 0。图片列可以填这个完整文件名，也可以只填 中山陵.jpg。「备注」列写注意事项，可以空着。同一城市已有同名地点时，地点本身会跳过，但这列备注仍会写进去。上架填「是」才上架，空着或「否」先下架。表格里的新类型会自动启用，新城市和新区域也会记下来。有地址的地点会在导入时向天地图查询坐标。
      </p>
      <input
        ref="importInput"
        accept=".zip,application/zip"
        class="mb-4"
        type="file"
        @change="onImportFile"
      />
      <p v-if="importReport" class="spec">
        <template v-if="importConfirmed">
          已导入 {{ importReport.summary.created }} 行，跳过 {{ importReport.summary.skip }} 行，失败 {{ importReport.summary.error }} 行，图片失败 {{ importReport.summary.imageFailed }} 行。
        </template>
        <template v-else>
          将新增 {{ importReport.summary.create }} 行，将跳过 {{ importReport.summary.skip }} 行，失败 {{ importReport.summary.error }} 行。确认后才会写入。
        </template>
      </p>
      <Table
        v-if="importReport"
        :columns="importColumns"
        :data-source="importReport.rows"
        :loading="importing"
        :pagination="{ pageSize: 8 }"
        row-key="row"
        size="small"
      >
        <template #bodyCell="{ column, record }">
          <template v-if="column.key === 'importActive'">{{ record.active ? '是' : '否' }}</template>
          <template v-else-if="column.key === 'importStatus'">
            <Tag :color="importStatusColor(record.status)">{{ importStatusText(record.status) }}</Tag>
          </template>
        </template>
      </Table>
      <Space class="import-actions">
        <Button @click="closeImport">{{ importConfirmed ? '完成' : '取消' }}</Button>
        <Button
          v-if="!importConfirmed"
          :disabled="importing || !importReport || importReport.summary.create === 0"
          :loading="importing"
          type="primary"
          @click="runImport"
        >
          确认导入
        </Button>
      </Space>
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

.import-actions {
  display: flex;
  justify-content: flex-end;
  margin-top: 16px;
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
