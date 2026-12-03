<script lang="ts" setup>
import { computed, onMounted, reactive, ref } from 'vue';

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
const platform = ref<AppRelease['platform'] | ''>('');
const open = ref(false);
const saving = ref(false);
const uploadPercent = ref(0);
const file = ref<File | null>(null);
const fileInput = ref<HTMLInputElement | null>(null);

const form = reactive({
  force: false,
  notes: '',
  platform: 'android' as AppRelease['platform'],
  publish: true,
  storeUrl: '',
  versionCode: 1,
  versionName: '',
});

const platforms = [
  { label: 'Android', value: 'android' },
  { label: '鸿蒙', value: 'harmony' },
  { label: 'iOS', value: 'ios' },
];

const columns = [
  { dataIndex: 'platform', key: 'platform', title: '平台', width: 100 },
  { dataIndex: 'versionName', title: '版本名', width: 110 },
  { dataIndex: 'versionCode', title: '版本号', width: 110 },
  { dataIndex: 'notes', title: '更新说明' },
  { dataIndex: 'fileSize', key: 'file', title: '安装包', width: 160 },
  { dataIndex: 'force', key: 'force', title: '强制', width: 80 },
  { dataIndex: 'status', key: 'status', title: '状态', width: 110 },
  { key: 'action', title: '操作', width: 180 },
];

const needsPackage = computed(() => form.platform !== 'ios');

function platformLabel(value: string) {
  return platforms.find((item) => item.value === value)?.label || value;
}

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
  if (row.platform === 'ios') return row.storeUrl || '更新链接';
  if (!row.fileSize) return '—';
  const mb = row.fileSize / (1024 * 1024);
  return `${mb >= 10 ? mb.toFixed(0) : mb.toFixed(1)} MB`;
}

async function load() {
  items.value = (await listAppReleases(platform.value || undefined)).items;
}

function blank() {
  form.platform = 'android';
  form.versionName = '';
  form.versionCode = 1;
  form.notes = '';
  form.force = false;
  form.storeUrl = '';
  form.publish = true;
  file.value = null;
  uploadPercent.value = 0;
  if (fileInput.value) fileInput.value.value = '';
  open.value = true;
}

function onFile(event: Event) {
  const picked = (event.target as HTMLInputElement).files?.[0] ?? null;
  if (!picked) {
    file.value = null;
    return;
  }
  const name = picked.name.toLowerCase();
  const expected = form.platform === 'harmony' ? '.hap' : '.apk';
  if (form.platform !== 'ios' && !name.endsWith(expected)) {
    message.warning(form.platform === 'harmony' ? '请选择 hap 安装包' : '请选择 apk 安装包');
    if (fileInput.value) fileInput.value.value = '';
    file.value = null;
    return;
  }
  if (picked.size > 200 * 1024 * 1024) {
    message.warning('安装包不能超过 200MB');
    if (fileInput.value) fileInput.value.value = '';
    file.value = null;
    return;
  }
  file.value = picked;
}

async function save() {
  if (!form.versionName.trim()) {
    message.warning('请填写版本名，例如 0.9.1');
    return;
  }
  if (!Number.isInteger(form.versionCode) || form.versionCode < 1) {
    message.warning('版本号需要是大于 0 的整数');
    return;
  }
  if (form.platform === 'ios' && !form.storeUrl.trim().startsWith('https://')) {
    message.warning('iOS 请填写 https 开头的 App Store 或 TestFlight 链接');
    return;
  }
  if (needsPackage.value && !file.value) {
    message.warning('请选择安装包，它会直接上传到七牛');
    return;
  }
  saving.value = true;
  uploadPercent.value = 0;
  try {
    let objectKey = '';
    let sha256 = '';
    let fileName = '';
    if (file.value && needsPackage.value) {
      const grant = await requestReleaseUpload({
        fileName: file.value.name,
        platform: form.platform as 'android' | 'harmony',
        sizeBytes: file.value.size,
      });
      await uploadReleaseToQiniu(grant, file.value, (percent) => {
        uploadPercent.value = percent;
      });
      sha256 = await sha256OfFile(file.value);
      objectKey = grant.objectKey;
      fileName = file.value.name;
    }
    await createAppRelease({
      fileName,
      force: form.force,
      notes: form.notes.trim(),
      objectKey,
      platform: form.platform,
      publish: form.publish,
      sha256,
      storeUrl: form.storeUrl.trim(),
      versionCode: form.versionCode,
      versionName: form.versionName.trim(),
    });
    message.success(form.publish ? '已发布，打开 App 后会提示更新' : '已保存，尚未发布');
    open.value = false;
    await load();
  } catch (error) {
    message.error(error instanceof Error ? error.message : '保存失败');
  } finally {
    saving.value = false;
  }
}

async function publish(row: AppRelease) {
  await publishAppRelease(row.id);
  message.success('已发布');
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
    <p class="hint">
      Android 和鸿蒙的安装包直接上传到七牛的 app-releases 目录，不经过服务器。版本号填安装包里的整数：Android 看 versionCode，鸿蒙看 versionCode，iOS 看构建号。必须大于用户手机上的版本，用户打开 App 后才会提示更新。
    </p>
    <Space class="mb-4">
      <Select
        v-model:value="platform"
        allow-clear
        placeholder="全部平台"
        style="width: 140px"
        :options="platforms"
        @change="load"
      />
      <Button type="primary" @click="blank">发布新版本</Button>
    </Space>
    <Table :columns="columns" :data-source="items" :pagination="false" row-key="id">
      <template #bodyCell="{ column, record }">
        <template v-if="column.key === 'platform'">{{ platformLabel(record.platform) }}</template>
        <template v-else-if="column.key === 'file'">{{ sizeText(record as AppRelease) }}</template>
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

    <Modal
      v-model:open="open"
      :confirm-loading="saving"
      :mask-closable="!saving"
      title="发布新版本"
      ok-text="保存"
      @ok="save"
    >
      <Form layout="vertical">
        <FormItem label="平台">
          <Select v-model:value="form.platform" :options="platforms" />
        </FormItem>
        <FormItem label="版本名">
          <Input v-model:value="form.versionName" placeholder="0.9.1" />
        </FormItem>
        <FormItem label="版本号">
          <InputNumber v-model:value="form.versionCode" :min="1" :precision="0" style="width: 100%" />
        </FormItem>
        <FormItem label="更新说明">
          <Input.TextArea v-model:value="form.notes" :rows="4" placeholder="这次更新了什么" />
        </FormItem>
        <FormItem v-if="needsPackage" label="安装包">
          <input
            ref="fileInput"
            class="file"
            type="file"
            :accept="form.platform === 'harmony' ? '.hap' : '.apk'"
            @change="onFile"
          />
          <div v-if="file" class="file-name">{{ file.name }}</div>
          <div v-if="saving && uploadPercent > 0" class="file-name">正在上传到七牛 {{ uploadPercent }}%</div>
        </FormItem>
        <FormItem :label="form.platform === 'ios' ? '更新链接' : '商店链接（可选）'">
          <Input
            v-model:value="form.storeUrl"
            placeholder="https://"
          />
        </FormItem>
        <FormItem label="强制更新">
          <Switch v-model:checked="form.force" />
          <span class="switch-hint">打开后，低于这个版本的用户必须更新才能继续使用</span>
        </FormItem>
        <FormItem label="保存后立即发布">
          <Switch v-model:checked="form.publish" />
        </FormItem>
      </Form>
    </Modal>
  </div>
</template>

<style scoped>
.hint {
  margin-bottom: 16px;
  color: hsl(var(--muted-foreground));
  line-height: 1.6;
}

.file-name,
.switch-hint {
  margin-top: 6px;
  color: hsl(var(--muted-foreground));
}

.switch-hint {
  margin-left: 8px;
}

.file {
  color: hsl(var(--foreground));
}
</style>
