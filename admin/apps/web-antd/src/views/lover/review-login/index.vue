<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Button, Switch, message } from 'ant-design-vue';

import { getReviewLogin, saveReviewLogin } from '#/api/lover';

const loading = ref(false);
const saving = ref(false);
const enabled = ref(false);
const phone = ref('');

async function load() {
  loading.value = true;
  try {
    const setting = await getReviewLogin();
    enabled.value = setting.enabled;
    phone.value = setting.phone;
  } finally {
    loading.value = false;
  }
}

async function save() {
  saving.value = true;
  try {
    const saved = await saveReviewLogin(enabled.value);
    enabled.value = saved.enabled;
    phone.value = saved.phone;
    message.success(saved.enabled ? '审核账号已打开' : '审核账号已关闭');
  } finally {
    saving.value = false;
  }
}

onMounted(load);
</script>

<template>
  <div class="page">
    <p class="hint">
      打开后，审核手机号可以使用固定验证码登录，并且不会发送短信。关闭后，这个号码只能走普通短信验证码，固定验证码不再有效。
    </p>
    <p class="phone">{{ phone || '加载中' }}</p>
    <div class="row">
      <span>允许审核登录</span>
      <Switch v-model:checked="enabled" :loading="loading" />
    </div>
    <Button type="primary" :loading="saving" @click="save">保存</Button>
  </div>
</template>

<style scoped>
.page {
  max-width: 720px;
  padding: 16px;
}

.hint {
  margin-bottom: 16px;
  color: hsl(var(--muted-foreground));
  line-height: 1.6;
}

.phone {
  margin-bottom: 12px;
  font-size: 18px;
  font-weight: 600;
}

.row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  max-width: 320px;
  margin-bottom: 16px;
}
</style>
