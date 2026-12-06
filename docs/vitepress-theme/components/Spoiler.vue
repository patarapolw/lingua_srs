<script setup>
// <Spoiler>text</Spoiler>: the text blurred until hovered, or tapped,
// which keeps it shown until tapped again, as in the app.
import { ref } from 'vue'

const shown = ref(false)
</script>

<template>
  <span
    class="spoiler"
    :class="{ show: shown }"
    role="button"
    tabindex="0"
    :title="shown ? null : 'Tap to reveal'"
    @click="shown = !shown"
    @keydown.enter.prevent="shown = !shown"
    @keydown.space.prevent="shown = !shown"
    ><slot
  /></span>
</template>
