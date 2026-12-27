<template>
  <div class="buttons">
    <button
      class="button"
      :class="{ 'is-loading': importLoading }"
      :disabled="importLoading"
      @click="() => importVideos()"
    >
      Import
    </button>
  </div>
  <table class="table">
    <thead>
      <tr>
        <th>Name</th>
        <th>Tags</th>
        <th>Streaming</th>
        <th>Control</th>
      </tr>
    </thead>
    <tfoot>
      <tr>
        <th>Name</th>
        <th>Tags</th>
        <th>Streaming</th>
        <th>Control</th>
      </tr>
    </tfoot>
    <tbody>
      <tr v-for="(video, index) in videoList" :key="index">
        <td>
          {{ video.title }}
        </td>
        <td>
          <div class="tags">
            <Tag
              v-for="(tag, index) in video.tags"
              :key="`tag-${index}`"
              :id="tag.id"
              :name="tag.name"
            />
          </div>
        </td>
        <td>
          <div class="checkbox">
            <input type="checkbox" disabled :checked="video.m3u8Path ? true : false" />
          </div>
        </td>
        <td class="buttons">
          <button class="button is-small">Edit</button>
          <button class="button is-small is-danger" @click="() => onClickDelete(video.id)">
            Delete
          </button>
          <button
            v-if="!video.m3u8Path"
            class="button is-small"
            :disabled="convertLoading || convertRequestedIds.includes(video.id)"
            @click="() => convertStreamingVideo({ videoId: video.id })"
          >
            Convert
          </button>
        </td>
      </tr>
    </tbody>
  </table>
  <OkCancelModal v-model="modalVisible" @ok="onDelete" @cancel="onCancelDelete">
    <div class="content">
      <p>
        Deleting
        <span class="has-text-weight-bold">"{{ deletingVideo?.title }}"</span>.
      </p>
      <p>Continue?</p>
    </div>
  </OkCancelModal>
</template>

<script setup lang="ts">
import Tag from '@/components/Tag.vue'

import { type Ref, ref, computed } from 'vue'

import { useQuery, provideApolloClient, useMutation } from '@vue/apollo-composable'
import gql from 'graphql-tag'
import apolloClient from '@/utils/apolloClient'

import { useBanner } from '@/stores/banner'

import OkCancelModal from '@/views/modal/OkCancelModal.vue'

const { setBanner } = useBanner()

const modalVisible: Ref<boolean> = ref(false)
const deletingVideo: Ref<{
  id: string
  title: string
} | null> = ref(null)

const videoListQuery = gql`
  query videoListQuery {
    videos {
      id
      title
      m3u8Path
      tags {
        id
        name
      }
    }
  }
`
const query = provideApolloClient(apolloClient)(() =>
  useQuery(videoListQuery, null, () => ({
    fetchPolicy: 'cache-and-network'
  }))
)

const importVideosMutation = gql`
  mutation importVideosMutation {
    importVideos(input: {}) {
      videos {
        id
        title
        m3u8Path
        tags {
          id
          name
        }
      }
    }
  }
`
const {
  mutate: importVideos,
  loading: importLoading,
  onDone: onVideosImported,
  onError: onVideosImportFailed
} = useMutation(importVideosMutation, () => ({
  update: (cache, { data: { importVideos } }) => {
    cache.writeQuery({ query: videoListQuery, data: { videos: importVideos.videos } })
  }
}))

onVideosImported(() => {
  setBanner('Info', 'Success', 'VIDEOS_DIR の動画を取り込みました.')
})

onVideosImportFailed((error) => {
  setBanner('Error', 'Error', String(error))
})

const deleteVideoMutation = gql`
  mutation deleteVideoMutation($id: ID!) {
    deleteVideo(input: { id: $id }) {
      id
    }
  }
`
const {
  mutate: deleteVideo,
  onDone: onVideoDeleted,
  onError: onVideoDeleteFailed
} = useMutation(deleteVideoMutation, () => ({
  variables: {
    id: deletingVideo.value?.id
  },
  update: (cache, { data: { deleteVideo } }) => {
    let data: any = cache.readQuery({ query: videoListQuery })
    data = {
      ...data,
      videos: [...data.videos.filter((tag: any) => tag.id !== deleteVideo.id)]
    }
    cache.writeQuery({ query: videoListQuery, data })
  }
}))

const convertStreamingVideoMutation = gql`
  mutation convertStreamingVideoMutation($videoId: ID!) {
    convertStreamingVideo(input: { videoId: $videoId }) {
      id
    }
  }
`
const {
  mutate: convertStreamingVideo,
  loading: convertLoading,
  onDone: onVideoConverted,
  onError: onVideoConvertFailed
} = useMutation(convertStreamingVideoMutation)
const convertRequestedIds: Ref<Array<string>> = ref([])

onVideoConverted((result) => {
  convertRequestedIds.value.push(result.data.convertStreamingVideo.id)
  setBanner('Info', 'Success', 'ストリーミング動画の変換をリクエストしました.')
})

onVideoConvertFailed(() => {
  setBanner('Error', 'Error', 'ストリーミング動画の変換のリクエストに失敗しました.')
})

const videoList = computed(() => query.result.value?.videos ?? [])

onVideoDeleted(() => {
  if (!deletingVideo.value) return
  setBanner('Info', 'Success', `"${deletingVideo.value?.title}" is deleted.`)
  deletingVideo.value = null
})

onVideoDeleteFailed((error) => {
  if (!deletingVideo.value) return
  setBanner('Error', 'Error', String(error))
  deletingVideo.value = null
})

const onClickDelete = (tagId: string) => {
  modalVisible.value = true
  deletingVideo.value = videoList.value.find((tag: any) => tag.id === tagId)
}

const onDelete = () => {
  modalVisible.value = false
  deleteVideo()
}

const onCancelDelete = () => {
  modalVisible.value = false
  deletingVideo.value = null
}
</script>

<style scoped>
.table {
  width: 100%;
  background-color: var(--bg-color);
}
</style>
