<script lang="ts" setup>
import { onMounted, reactive, ref } from 'vue';

import {
  Button,
  Form,
  FormItem,
  Input,
  InputNumber,
  Progress,
  Space,
  Switch,
  Table,
  Tag,
  message,
} from 'ant-design-vue';

import {
  archiveAppRelease,
  createAppRelease,
  deleteAppRelease,
  listAppReleases,
  publishAppRelease,
  requestReleaseUpload,
  sha256OfFile,
  updateAppRelease,
  uploadReleaseToQiniu,
  type AppRelease,
} from '#/api/lover';

const items = ref<AppRelease[]>([]);
const saving = ref(false);
const uploadPercent = ref(0);
const file = ref<File | null>(null);
const fileInput = ref<HTMLInputElement | null>(null);

const form = reactive({
  notes: '',
  versionCode: 1,
  versionName: '',
});

const columns = [
  { dataIndex: 'versionName', title: '版本名', width: 110 },
  { dataIndex: 'versionCode', title: '版本号', width: 100 },
  { dataIndex: 'notes', title: '更新说明' },
  { dataIndex: 'fileSize', key: 'file', title: '安装包', width: 120 },
  { key: 'link', title: '下载链接', width: 120 },
  { dataIndex: 'force', key: 'force', title: '强制', width: 80 },
  { dataIndex: 'status', key: 'status', title: '状态', width: 110 },
  { key: 'action', title: '发布', width: 160 },
];

function statusLabel(value: AppRelease['status']) {
  if (value === 'published') return '当前版本';
  if (value === 'archived') return '已下线';
  return '待发布';
}

function statusColor(value: AppRelease['status']) {
  if (value === 'published') return 'success';
  if (value === 'archived') return 'default';
  return 'processing';
}

function sizeText(row: AppRelease) {
  if (!row.fileSize) return '—';
  const mb = row.fileSize / (1024 * 1024);
  return `${mb >= 10 ? mb.toFixed(0) : mb.toFixed(1)} MB`;
}

async function load() {
  items.value = (await listAppReleases('android')).items;
}

function resetFile() {
  file.value = null;
  uploadPercent.value = 0;
  if (fileInput.value) fileInput.value.value = '';
}

function onFile(event: Event) {
  const picked = (event.target as HTMLInputElement).files?.[0] ?? null;
  if (!picked) {
    file.value = null;
    return;
  }
  if (!picked.name.toLowerCase().endsWith('.apk')) {
    message.warning('请选择 apk 安装包');
    resetFile();
    return;
  }
  if (picked.size > 200 * 1024 * 1024) {
    message.warning('安装包不能超过 200MB');
    resetFile();
    return;
  }
  file.value = picked;
}

async function copyLink(row: AppRelease) {
  if (!row.downloadUrl) {
    message.warning('这个版本还没有下载链接');
    return;
  }
  await navigator.clipboard.writeText(row.downloadUrl);
  message.success('下载链接已复制');
}

async function upload() {
  if (!form.versionName.trim()) {
    message.warning('请填写版本名，例如 0.9.1');
    return;
  }
  if (!Number.isInteger(form.versionCode) || form.versionCode < 1) {
    message.warning('版本号需要是大于 0 的整数，和安装包里的 versionCode 一致');
    return;
  }
  if (!file.value) {
    message.warning('请选择 APK');
    return;
  }
  saving.value = true;
  uploadPercent.value = 0;
  try {
    const grant = await requestReleaseUpload({
      fileName: file.value.name,
      platform: 'android',
      sizeBytes: file.value.size,
    });
    await uploadReleaseToQiniu(grant, file.value, (percent) => {
      uploadPercent.value = percent;
    });
    const sha256 = await sha256OfFile(file.value);
    await createAppRelease({
      fileName: file.value.name,
      force: false,
      notes: form.notes.trim(),
      objectKey: grant.objectKey,
      platform: 'android',
      publish: false,
      sha256,
      versionCode: form.versionCode,
      versionName: form.versionName.trim(),
    });
    message.success('APK 已上传，下载链接已保存。需要发布时再点发布。');
    form.versionName = '';
    form.notes = '';
    resetFile();
    await load();
  } catch (error) {
    message.error(error instanceof Error ? error.message : '上传失败');
  } finally {
    saving.value = false;
  }
}

async function publish(row: AppRelease) {
  await publishAppRelease(row.id);
  message.success('已发布，打开 App 后会提示更新');
  await load();
}

async function archive(row: AppRelease) {
  await archiveAppRelease(row.id);
  message.success('已下线，用户不会再收到这个版本');
  await load();
}

async function remove(row: AppRelease) {
  await deleteAppRelease(row.id);
  message.success('已删除');
  await load();
}

async function changeForce(row: AppRelease, force: boolean) {
  await updateAppRelease(row.id, { force });
  row.force = force;
}

onMounted(load);
</script>

<template>
  <div class="p-4">
    <section class="panel">
      <h2>上传 APK</h2>
      <p class="hint">
        只处理安卓安装包。选好 APK 并上传后，下载链接会自动保存。鸿蒙和 iOS 不在这里上传，也不在这里发布。
      </p>
      <Form layout="vertical">
        <div class="fields">
          <FormItem label="版本名">
            <Input v-model:value="form.versionName" placeholder="0.9.1" />
          </FormItem>
          <FormItem label="版本号">
            <InputNumber v-model:value="form.versionCode" :min="1" :precision="0" style="width: 100%" />
          </FormItem>
        </div>
        <FormItem label="更新说明">
          <Input.TextArea v-model:value="form.notes" :rows="3" placeholder="这次更新了什么" />
        </FormItem>
        <FormItem label="APK">
          <input ref="fileInput" class="file" type="file" accept=".apk,application/vnd.android.package-archive" @change="onFile" />
          <div v-if="file" class="file-name">{{ file.name }}</div>
          <Progress v-if="saving" class="progress" :percent="uploadPercent" />
        </FormItem>
        <Button type="primary" :loading="saving" @click="upload">上传并保存链接</Button>
      </Form>
    </section>

    <section class="panel">
      <h2>发布版本</h2>
      <p class="hint">这里只发布已经上传好的安卓版本。上传和发布分开，未点发布之前用户不会收到更新。</p>
      <Table :columns="columns" :data-source="items" :pagination="false" row-key="id">
        <template #bodyCell="{ column, record }">
          <template v-if="column.key === 'file'">{{ sizeText(record as AppRelease) }}</template>
          <template v-else-if="column.key === 'link'">
            <Button v-if="record.downloadUrl" type="link" @click="copyLink(record as AppRelease)">复制链接</Button>
            <span v-else>—</span>
          </template>
          <template v-else-if="column.key === 'force'">
            <Switch
              :checked="record.force"
              :disabled="record.status === 'archived'"
              @change="(checked) => changeForce(record as AppRelease, Boolean(checked))"
            />
          </template>
          <template v-else-if="column.key === 'status'">
            <Tag :color="statusColor(record.status)">{{ statusLabel(record.status) }}</Tag>
          </template>
          <template v-else-if="column.key === 'action'">
            <Space>
              <Button v-if="record.status === 'draft'" type="link" @click="publish(record as AppRelease)">发布</Button>
              <Button v-if="record.status === 'published'" type="link" @click="archive(record as AppRelease)">下线</Button>
              <Button
                v-if="record.status !== 'published'"
                danger
                type="link"
                @click="remove(record as AppRelease)"
              >
                删除
              </Button>
            </Space>
          </template>
        </template>
      </Table>
    </section>
  </div>
</template>

<style scoped>
.panel {
  margin-bottom: 20px;
  padding: 16px;
  border: 1px solid hsl(var(--border));
  border-radius: 12px;
  background: hsl(var(--card, var(--background)));
}

h2 {
  margin: 0 0 8px;
  color: hsl(var(--foreground));
  font-size: 16px;
  font-weight: 600;
}

.hint {
  margin-bottom: 16px;
  color: hsl(var(--muted-foreground));
  line-height: 1.6;
}

.fields {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 180px;
  gap: 12px;
}

.file-name,
.progress {
  margin-top: 8px;
}

.file-name {
  color: hsl(var(--muted-foreground));
}

.file {
  color: hsl(var(--foreground));
}
</style>
