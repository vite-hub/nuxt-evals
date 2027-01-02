<script setup lang="ts">
import { AgentSessionDetailsRow } from "@vite-hub/ui"

// ViteHub's row with an icon by name. The row's own props (label, value, title, tone) fall through to it.
defineProps<{ icon: string }>()
</script>

<template>
  <AgentSessionDetailsRow>
    <template #icon>
      <UIcon :name="icon" />
    </template>
  </AgentSessionDetailsRow>
</template>
