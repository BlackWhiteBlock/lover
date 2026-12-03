<script lang="ts" setup>
import { onMounted, reactive, ref } from 'vue';

import { Button, Form, FormItem, Input, message } from 'ant-design-vue';

import { getLegalLinks, saveLegalLinks } from '#/api/lover';

const saving = ref(false);
const form = reactive({
  privacyUrl: '',
  termsUrl: '',
});

async function load() {
  const links = await getLegalLinks();
  form.privacyUrl = links.privacyUrl;
  form.termsUrl = links.termsUrl;
}

async function save() {
  saving.value = true;
  try {
    const saved = await saveLegalLinks({
      privacyUrl: form.privacyUrl.trim(),
      termsUrl: form.termsUrl.trim(),
    });
    form.privacyUrl = saved.privacyUrl;
    form.termsUrl = saved.termsUrl;
    message.success('已保存，App 里打开的就是这两个地址');
  } finally {
    saving.value = false;
  }
}

onMounted(load);
</script>

<template>
  <div class="page">
    <p class="hint">
      现在填的是 App 里原来的协议页。以后协议放到官网上，把这里改成官网地址即可。用户在 App 里打开协议，就会打开你填的页面，不用重新发版。
    </p>
    <Form layout="vertical">
      <FormItem label="隐私政策">
        <Input v-model:value="form.privacyUrl" placeholder="https://" />
      </FormItem>
      <FormItem label="用户协议">
        <Input v-model:value="form.termsUrl" placeholder="https://" />
      </FormItem>
      <Button type="primary" :loading="saving" @click="save">保存</Button>
    </Form>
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
</style>
