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
  Progress,
  Select,
  Space,
  Switch,
  Table,
  Tag,
  Tooltip,
  message,
} from 'ant-design-vue';

import {
  createPlace,
  deletePlace,
  downloadPlaceImportTemplate,
  getPlaceImportJob,
  listOutingCities,
  listPlaceCategories,
  listPlaces,
  startPlaceImport,
  updatePlace,
  uploadPlaceImage,
  type OutingCity,
  type OutingPlace,
  type OutingPlaceCategory,
  type PlaceImportReport,
} from '#/api/lover';

import { readZipCity } from './read-zip-city';

const items = ref<OutingPlace[]>([]);
const open = ref(false);
const editingId = ref('');
const currentImage = ref('');
const previewUrl = ref('');
const picked = ref<File | null>(null);
const fileInput = ref<HTMLInputElement | null>(null);
const cities = ref<OutingCity[]>([]);
const categories = ref<OutingPlaceCategory[]>([]);
type ImportPhase = 'done' | 'failed' | 'importing' | 'ready' | 'uploading' | 'waiting';

interface ImportTask {
  city: string;
  cityState: 'found' | 'missing' | 'pending';
  done: number;
  error: string;
  file: File;
  id: string;
  name: string;
  phase: ImportPhase;
  report: PlaceImportReport | null;
  total: number;
  uploadPercent: number;
}

const importOpen = ref(false);
const importInput = ref<HTMLInputElement | null>(null);
const importQueue = ref<ImportTask[]>([]);
const focusedImportId = ref('');
const importRunning = ref(false);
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

const importBusy = computed(() =>
  importQueue.value.some((task) =>
    task.phase === 'waiting' || task.phase === 'uploading' || task.phase === 'importing',
  ),
);

const focusedImport = computed(() =>
  importQueue.value.find((task) => task.id === focusedImportId.value) ?? null,
);

const readyImportCount = computed(() =>
  importQueue.value.filter((task) => task.phase === 'ready').length,
);

const importHeadline = computed(() => {
  const tasks = importQueue.value;
  if (!tasks.length) return '';
  const finished = tasks.filter((task) => task.phase === 'done' || task.phase === 'failed').length;
  const current = tasks.find((task) => task.phase === 'uploading' || task.phase === 'importing');
  if (current) return `正在处理 ${finished + 1} / ${tasks.length}：${taskTitle(current)}`;
  if (readyImportCount.value > 0) return `已添加 ${readyImportCount.value} 个压缩包，点开始导入后再上传`;
  const failed = tasks.filter((task) => task.phase === 'failed').length;
  return failed
    ? `这一批已结束，${tasks.length - failed} 个完成，${failed} 个失败`
    : `这一批已结束，共 ${tasks.length} 个压缩包`;
});

function resetImport() {
  importQueue.value = [];
  focusedImportId.value = '';
  if (importInput.value) importInput.value.value = '';
}

function openImport() {
  if (!importBusy.value) resetImport();
  importOpen.value = true;
}

function closeImport() {
  if (importBusy.value) {
    message.warning('这一批还在导入，请等它完成');
    return;
  }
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

function sleep(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function importErrorText(error: unknown) {
  const data = (error as { response?: { data?: { error?: { message?: string } } } })?.response?.data;
  return data?.error?.message || (error instanceof Error ? error.message : '') || '导入失败';
}

function pickImportFiles() {
  importInput.value?.click();
}

function onImportFiles(event: Event) {
  const input = event.target as HTMLInputElement;
  const files = [...(input.files ?? [])];
  input.value = '';
  const zips = files.filter((file) => file.name.toLowerCase().endsWith('.zip'));
  if (zips.length !== files.length) message.warning('只接收 zip 压缩包');
  if (!zips.length) return;
  for (const file of zips) {
    importQueue.value.push({
      id: `${Date.now()}-${Math.random().toString(16).slice(2)}`,
      file,
      name: file.name,
      city: '',
      cityState: 'pending',
      phase: 'ready',
      uploadPercent: 0,
      done: 0,
      total: 0,
      error: '',
      report: null,
    });
  }
  for (const task of importQueue.value) {
    if (task.cityState === 'pending') void readTaskCity(task);
  }
}

async function readTaskCity(task: ImportTask) {
  try {
    task.city = await readZipCity(task.file);
    task.cityState = task.city ? 'found' : 'missing';
  } catch {
    task.city = '';
    task.cityState = 'missing';
  }
}

function removeImportTask(task: ImportTask) {
  if (task.phase !== 'ready') return;
  importQueue.value = importQueue.value.filter((item) => item.id !== task.id);
  if (focusedImportId.value === task.id) focusedImportId.value = '';
}

function startImport() {
  if (importRunning.value || readyImportCount.value === 0) return;
  for (const task of importQueue.value) {
    if (task.phase === 'ready') task.phase = 'waiting';
  }
  void pumpImportQueue();
}

function fileSizeText(size: number) {
  if (size >= 1024 * 1024) return `${(size / 1024 / 1024).toFixed(1)} MB`;
  if (size >= 1024) return `${Math.round(size / 1024)} KB`;
  return `${size} B`;
}

async function pumpImportQueue() {
  if (importRunning.value) return;
  importRunning.value = true;
  try {
    let task = importQueue.value.find((item) => item.phase === 'waiting');
    while (task) {
      await runImportTask(task);
      task = importQueue.value.find((item) => item.phase === 'waiting');
    }
    if (importQueue.value.some((item) => item.phase === 'done')) await load();
  } finally {
    importRunning.value = false;
    if (importQueue.value.some((item) => item.phase === 'waiting')) void pumpImportQueue();
  }
}

async function runImportTask(task: ImportTask) {
  focusedImportId.value = task.id;
  task.phase = 'uploading';
  task.error = '';
  try {
    const started = await startPlaceImport(task.file, (percent) => {
      task.uploadPercent = percent;
    });
    task.phase = 'importing';
    task.uploadPercent = 100;
    while (task.phase === 'importing') {
      const job = await getPlaceImportJob(started.id);
      task.done = job.done;
      task.total = job.total;
      if (job.status === 'done' && job.report) {
        task.report = job.report;
        task.phase = 'done';
        task.done = job.report.rows.length;
        task.total = job.report.rows.length;
        break;
      }
      if (job.status === 'failed') {
        task.phase = 'failed';
        task.error = job.error || '导入失败';
        break;
      }
      await sleep(800);
    }
  } catch (error) {
    task.phase = 'failed';
    task.error = importErrorText(error);
  }
}

function taskPercent(task: ImportTask) {
  if (task.phase === 'done' || task.phase === 'failed') return 100;
  if (task.phase === 'uploading') return task.uploadPercent;
  if (task.phase === 'importing' && task.total > 0) {
    return Math.min(99, Math.round((task.done / task.total) * 100));
  }
  return 0;
}

function taskProgressStatus(task: ImportTask) {
  if (task.phase === 'failed') return 'exception';
  if (task.phase === 'done') return 'success';
  if (task.phase === 'waiting') return 'normal';
  return 'active';
}

function taskPhaseText(task: ImportTask) {
  if (task.phase === 'ready') return '待导入';
  if (task.phase === 'waiting') return '排队中';
  if (task.phase === 'uploading') return '正在上传';
  if (task.phase === 'importing') return '正在导入';
  if (task.phase === 'done') return '已完成';
  return '失败';
}

function taskPhaseColor(task: ImportTask) {
  if (task.phase === 'done') return 'success';
  if (task.phase === 'failed') return 'error';
  if (task.phase === 'waiting' || task.phase === 'ready') return 'default';
  return 'processing';
}

function taskTitle(task: ImportTask) {
  if (task.city) return task.city;
  if (task.cityState === 'pending') return '正在识别城市';
  return task.name;
}

function taskHint(task: ImportTask) {
  const file = task.city ? task.name : '';
  if (task.phase === 'ready') {
    return [file, fileSizeText(task.file.size), '还没上传'].filter(Boolean).join(' · ');
  }
  if (task.phase === 'waiting') return [file, '排队中，前面的压缩包导入完会自动开始'].filter(Boolean).join(' · ');
  if (task.phase === 'uploading') return [file, '正在把压缩包传到服务器'].filter(Boolean).join(' · ');
  if (task.phase === 'importing') {
    const progress = task.total > 0 ? `正在写入 ${task.done} / ${task.total}` : '正在打开压缩包';
    return [file, progress].filter(Boolean).join(' · ');
  }
  if (task.phase === 'failed') return [file, task.error || '导入失败'].filter(Boolean).join(' · ');
  const summary = task.report?.summary;
  const result = summary
    ? `新增 ${summary.created}，跳过 ${summary.skip}，失败 ${summary.error}，图片失败 ${summary.imageFailed}`
    : '已完成';
  return [file, result].filter(Boolean).join(' · ');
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
        <template v-else-if="column.key === 'note'">
          <Tooltip v-if="record.note" :overlay-inner-style="{ maxWidth: '360px', whiteSpace: 'pre-wrap' }">
            <template #title>{{ record.note }}</template>
            <span class="note-mark">有</span>
          </Tooltip>
          <span v-else>—</span>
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
      :closable="!importBusy"
      :footer="null"
      :keyboard="!importBusy"
      :mask-closable="false"
      :open="importOpen"
      :width="960"
      title="批量导入"
      @update:open="(open) => { if (!open) closeImport(); }"
    >
      <p class="spec">
        每个城市一个 zip。可以分几次添加，添加后先显示在下面，不会马上上传。全部加好后点「开始导入」，再按顺序一个一个执行。每个包里仍是「地点.xlsx」和 images 文件夹。同一城市已有同名地点时会跳过，备注仍会更新。
      </p>
      <Button class="import-add" @click="pickImportFiles">添加压缩包</Button>
      <input
        ref="importInput"
        accept=".zip,application/zip"
        class="import-file"
        multiple
        type="file"
        @change="onImportFiles"
      />
      <p v-if="importHeadline" class="import-headline">{{ importHeadline }}</p>
      <div
        v-for="task in importQueue"
        :key="task.id"
        :class="['import-task', task.phase, { focused: task.id === focusedImportId }]"
        @click="focusedImportId = task.id"
      >
        <div class="import-task-head">
          <span class="import-task-name">{{ taskTitle(task) }}</span>
          <Space>
            <Tag :color="taskPhaseColor(task)">{{ taskPhaseText(task) }}</Tag>
            <Button v-if="task.phase === 'ready'" type="link" @click.stop="removeImportTask(task)">移除</Button>
          </Space>
        </div>
        <Progress
          v-if="task.phase !== 'ready'"
          :percent="taskPercent(task)"
          :show-info="task.phase !== 'waiting'"
          :status="taskProgressStatus(task)"
        />
        <p class="spec">{{ taskHint(task) }}</p>
      </div>
      <Table
        v-if="focusedImport?.report"
        :columns="importColumns"
        :data-source="focusedImport.report.rows"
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
        <Button :disabled="importBusy" @click="closeImport">
          {{ importBusy ? '导入进行中' : '关闭' }}
        </Button>
        <Button
          :disabled="readyImportCount === 0 || importRunning"
          :loading="importRunning"
          type="primary"
          @click="startImport"
        >
          开始导入
        </Button>
      </Space>
    </Modal>
  </div>
</template>

<style scoped>
.spec {
  margin: 0 0 8px;
  color: hsl(var(--muted-foreground));
  font-size: 13px;
  line-height: 1.6;
}

.import-add {
  margin-bottom: 16px;
}

.import-file {
  display: none;
}

.import-headline {
  margin: 0 0 12px;
  color: hsl(var(--foreground));
  font-size: 14px;
  font-weight: 600;
}

.import-task {
  margin-bottom: 12px;
  padding: 12px 14px 4px;
  border: 1px solid hsl(var(--border));
  border-radius: 12px;
  background: hsl(var(--muted));
  cursor: pointer;
}

.import-task.uploading,
.import-task.importing,
.import-task.focused {
  border-color: hsl(var(--primary));
  background: hsl(var(--accent));
}

.import-task.waiting {
  background: transparent;
}

.import-task-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
}

.import-task-name {
  overflow: hidden;
  color: hsl(var(--foreground));
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.import-task :deep(.ant-progress-text) {
  color: hsl(var(--foreground));
}

.import-task :deep(.ant-progress-inner) {
  background: hsl(var(--background));
}

.note-mark {
  color: #b84f66;
  text-decoration: underline dotted;
  cursor: help;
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
