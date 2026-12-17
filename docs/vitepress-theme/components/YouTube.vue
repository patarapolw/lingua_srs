<script setup>
// <YouTube id="..." />, <YouTube list="..." /> or <YouTube src="..." />:
// an embedded player.
import { computed } from 'vue'

const props = defineProps({
  id: String,
  videoId: String,
  video_id: String,
  list: String,
  src: String,
  start: [String, Number],
  t: [String, Number],
})

// Seconds from `90`, `90s`, `1:30`, `1:02:03`, `1m30s` or `1h2m3s`.
function seconds(value) {
  const text = String(value ?? '').trim().toLowerCase()
  if (!text) return null
  const clock = text.match(/^(?:(\d+):)?(\d+):(\d{1,2})$/)
  if (clock) {
    if (+clock[3] >= 60) return null
    return (+(clock[1] || 0)) * 3600 + +clock[2] * 60 + +clock[3]
  }
  const units = text.match(/^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?$/)
  if (!units) return null
  return (+(units[1] || 0)) * 3600 + (+(units[2] || 0)) * 60 + +(units[3] || 0)
}

// The same rules as the app: `id` (or `video-id`, `video_id`), `list`, and
// `src` holding a video id or any YouTube link, and `start` (or `t`, or a
// `t` or `start` in the `src` link).
const embedUrl = computed(() => {
  let video = props.id || props.videoId || props.video_id
  let list = props.list
  let start = seconds(props.start ?? props.t)
  if (props.src) {
    let url = null
    try {
      url = new URL(props.src)
    } catch {
      video ||= props.src
    }
    if (url) {
      const path = url.pathname.split('/').filter(Boolean)
      list ||= url.searchParams.get('list')
      start ??= seconds(url.searchParams.get('t') ?? url.searchParams.get('start'))
      if (url.hostname.includes('youtu.be')) video ||= path[0]
      else if (path[0] === 'embed') video ||= path[1]
      else video ||= url.searchParams.get('v')
    }
  }
  if (video === 'videoseries') video = null
  if (!video && !list) return null
  const embed = new URL(
    `https://www.youtube.com/embed/${video || 'videoseries'}`,
  )
  if (list) embed.searchParams.set('list', list)
  if (start > 0) embed.searchParams.set('start', String(start))
  return embed.href
})
</script>

<template>
  <div v-if="embedUrl" class="lesson-youtube">
    <iframe
      :src="embedUrl"
      title="YouTube video"
      loading="lazy"
      allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
      referrerpolicy="strict-origin-when-cross-origin"
      allowfullscreen
    />
  </div>
</template>
