<script lang="ts" setup>
import { onMounted, ref } from 'vue';

import { Card, Col, Row, Statistic } from 'ant-design-vue';

import { getDashboard, type DashboardStats } from '#/api/lover';

const stats = ref<DashboardStats>({
  activeCoupleCount: 0,
  letterCount: 0,
  mediaCount: 0,
  newUserCount: 0,
  pendingBindCount: 0,
  pendingOutingCount: 0,
  userCount: 0,
});

onMounted(async () => {
  stats.value = await getDashboard();
});
</script>

<template>
  <div class="p-4">
    <Row :gutter="[16, 16]">
      <Col :span="6">
        <Card><Statistic title="用户总数" :value="stats.userCount" /></Card>
      </Col>
      <Col :span="6">
        <Card><Statistic title="今日新增" :value="stats.newUserCount" /></Card>
      </Col>
      <Col :span="6">
        <Card><Statistic title="绑定中的情侣" :value="stats.activeCoupleCount" /></Card>
      </Col>
      <Col :span="6">
        <Card><Statistic title="待回应绑定" :value="stats.pendingBindCount" /></Card>
      </Col>
      <Col :span="6">
        <Card><Statistic title="进行中的邀约" :value="stats.pendingOutingCount" /></Card>
      </Col>
      <Col :span="6">
        <Card><Statistic title="时光条数" :value="stats.mediaCount" /></Card>
      </Col>
      <Col :span="6">
        <Card><Statistic title="情书条数" :value="stats.letterCount" /></Card>
      </Col>
    </Row>
  </div>
</template>
