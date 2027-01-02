<script setup lang="ts">
import { computed, defineAsyncComponent, ref, watch } from "vue"
import {
  AgentSession,
  AgentSessionDetailsSection,
  AgentSessionTimeline,
  type AgentSessionSurface,
} from "@vite-hub/ui"
import type { ProjectView, RunSummary, SessionView, WorkspaceView } from "#shared/report"
import { harnessLabel, modelLabel, projectLabel } from "#shared/labels"
import { day, money, percent } from "../utils/format"
import { sessionItems, surfaceIcon } from "../utils/agent-session"
import { skillsOpened } from "../utils/agents"
import type { CheckSource } from "#shared/rubric"
import { type CodeOrigin, scoreText, queriedSource, sourceQuery } from "../utils/rubric"

const props = defineProps<{
  run: RunSummary
  summary: string | null
  session?: SessionView | null
  sessionStatus: string
  workspace?: WorkspaceView | null
  workspaceStatus: string
  /** The run's project, for the rubric and the reference app's grade. */
  project?: ProjectView | null
}>()

const PatchDiff = defineAsyncComponent(() => import("@vite-hub/ui").then(module => module.PatchDiff))
const diffOptions = { diffStyle: "unified", overflow: "wrap", theme: { dark: "github-dark-default", light: "pierre-light" } } as const
/** An edit's detail is `git diff` text, one file after another, or the agent's raw edit when the diff was too long. */
const filePatches = (detail = "") => detail.startsWith("diff --git ") ? detail.split(/^(?=diff --git )/m) : []

const surfaces: AgentSessionSurface[] = [
  ...(props.run.rubric ? [{ id: "rubric", label: "Rubric", icon: surfaceIcon("i-lucide-clipboard-check"), shortcut: "r" }] : []),
  { id: "files", label: "Files", icon: surfaceIcon("i-lucide-files"), shortcut: "f" },
  { id: "preview", label: "Preview", icon: surfaceIcon("i-lucide-app-window"), shortcut: "v" },
  ...(props.run.probes.length ? [{ id: "probes", label: "Probes", icon: surfaceIcon("i-lucide-list-checks"), shortcut: "p" }] : []),
  { id: "summary", label: "Summary", icon: surfaceIcon("i-lucide-file-text"), shortcut: "s" },
]

const items = computed(() => props.session ? sessionItems(props.session) : [])
const passed = computed(() => props.run.probes.filter(probe => probe.passed).length)
const layers = computed(() => (["gate", "runtime", "static", "judge"] as const)
  .map(layer => ({ layer, probes: props.run.probes.filter(probe => probe.layer === layer) }))
  .filter(group => group.probes.length))
const layerTitles = { gate: "Gate", runtime: "Runtime", static: "Static", judge: "Judge" }
const tokens = (value?: number) => value === undefined ? "–" : value >= 1e6 ? `${(value / 1e6).toFixed(1)}M` : value >= 1000 ? `${Math.round(value / 1000)}k` : String(value)
const minutes = (ms: number) => `${Math.floor(ms / 60_000)}m ${Math.round((ms % 60_000) / 1000)}s`
// A source link opens its file in the Files surface. The place is in the address, `?file=<path>&line=6-9`, so it can be
// shared; `#check-D10` opens the Rubric surface on that check.
// The surface and the panel stay unset until the address asks for one, so the session keeps the layout the reader left.
const surface = ref<string | null>()
const panelOpen = ref<boolean>()
const route = useRoute()
const router = useRouter()
const focus = ref<CheckSource>()
const runHref = (source: CheckSource) => `/runs/${props.run.id}?${sourceQuery(source)}`

function follow() {
  const source = queriedSource(route.query)
  if (source) {
    focus.value = source
    show("files")
  }
  else if (route.hash.startsWith("#check-") && props.run.rubric) show("rubric")
}
function show(id: string) {
  surface.value = id
  panelOpen.value = true
}
watch(() => route.fullPath, follow, { immediate: true })
/** A source link adds a history entry. A file picked in the tree replaces the entry, so the address names the open file. */
function open(source: CheckSource, picked = false) {
  const href = runHref(source)
  if (route.fullPath !== href) return void (picked ? router.replace(href) : router.push(href))
  // The router is at this file already: the same link again, or the rubric wrote `#check-D10` over it in the address.
  history.replaceState({ ...history.state, current: href }, "", href)
  follow()
}

const origin: CodeOrigin = {
  key: `run:${props.run.id}`,
  async read(path) {
    const file = await $fetch<{ after: string | null }>(`/api/runs/${props.run.id}/file`, { query: { path } })
    if (file.after === null) throw new Error("The run deleted this file.")
    return file.after
  },
  href: runHref,
  open,
}
// The reference app's files are on the project page, another page: its links open a new tab.
const compareOrigin: CodeOrigin = {
  key: `project:${props.run.project}`,
  read: async path => (await $fetch<{ content: string }>(`/api/projects/${props.run.project}/file`, { query: { path } })).content,
  href: source => `/projects/${props.run.project}?${sourceQuery(source)}`,
}

const audit = computed(() => props.run.diagnostics.audit)
const title = computed(() => `${projectLabel(props.run.project)} · ${harnessLabel(props.run.harness)} ${props.run.setup}${props.run.repeat}`)
</script>

<template>
  <AgentSession
    v-model:surface="surface"
    v-model:panel-open="panelOpen"
    :title="title"
    :subtitle="`${modelLabel(run.model)} · ${run.reasoning}`"
    :surfaces="surfaces"
    :storage-key="run.rubric ? 'nuxt-evals:rubric-run-layout' : 'nuxt-evals:run-layout'"
    :default-surface="run.rubric ? 'rubric' : 'files'"
    :default-panel-open="true"
    :default-width="640"
  >
    <template #heading>
      <NuxtLink
        to="/"
        class="text-sm text-dimmed transition-colors hover:text-highlighted"
        aria-label="Back to the results"
      >
        Results
      </NuxtLink>
      <span
        class="text-dimmed"
        aria-hidden="true"
      >/</span>
      <h1 data-slot="agent-session-title">
        {{ title }}
      </h1>
      <span data-slot="agent-session-subtitle">{{ modelLabel(run.model) }} · {{ run.reasoning }}</span>
    </template>

    <AgentSessionTimeline
      v-if="session"
      :items="items"
    >
      <template #work-detail="{ entry }">
        <template v-if="entry.kind === 'edit' && filePatches(entry.detail).length">
          <PatchDiff
            v-for="patch in filePatches(entry.detail)"
            :key="patch.slice(0, 200)"
            :patch="patch"
            :options="diffOptions"
          />
        </template>
      </template>
    </AgentSessionTimeline>
    <p
      v-else
      class="px-1 py-6 text-sm text-muted"
    >
      {{ sessionStatus === "error" ? "This run has no session file." : "Loading the session…" }}
    </p>

    <template #details>
      <AgentSessionDetailsSection title="Result">
        <AgentSessionDetailsRow
          v-if="run.rubric"
          icon="i-lucide-clipboard-check"
          label="Score"
          :value="`${scoreText(run.rubric.score)} of 100`"
        />
        <AgentSessionDetailsRow
          v-if="run.rubric && project?.reference"
          icon="i-lucide-medal"
          label="Reference"
          :value="`${scoreText(project.reference.score)} of 100`"
          class="text-muted"
        />
        <AgentSessionDetailsRow
          v-if="run.probes.length"
          icon="i-lucide-circle-check"
          label="Probes"
          :value="`${passed}/${run.probes.length}`"
          :tone="passed === run.probes.length ? 'success' : 'neutral'"
        />
        <AgentSessionDetailsRow
          v-if="!run.rubric"
          icon="i-lucide-percent"
          label="Score"
          :value="percent(run.score)"
        />
        <AgentSessionDetailsRow
          v-if="audit"
          icon="i-lucide-shield-check"
          label="Audit"
          :value="audit.passed ? 'Clean' : audit.problems.length === 1 ? '1 problem' : `${audit.problems.length} problems`"
          :tone="audit.passed ? 'neutral' : 'error'"
          :title="audit.problems.join('\n') || undefined"
        />
        <AgentSessionDetailsRow
          v-if="workspace"
          icon="i-lucide-file-diff"
          label="Changed files"
          :value="workspace.changes.length"
        />
      </AgentSessionDetailsSection>
      <AgentSessionDetailsSection title="Agent">
        <AgentSessionDetailsRow
          icon="i-lucide-bot"
          :label="harnessLabel(run.harness)"
          :value="`Setup ${run.setup}`"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-cpu"
          :label="modelLabel(run.model)"
          :value="run.reasoning"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-plug"
          label="Nuxt MCP"
          :value="run.diagnostics.mcpCalls === 1 ? '1 call' : `${run.diagnostics.mcpCalls} calls`"
          class="text-muted"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-sparkles"
          :label="skillsOpened(run) ? 'Skills opened' : 'Skill reads'"
          :value="skillsOpened(run)?.join(', ') || (skillsOpened(run) ? 'none' : run.diagnostics.skillReads)"
          class="text-muted"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-globe"
          label="Web fetches"
          :value="run.diagnostics.webFetches"
          class="text-muted"
        />
      </AgentSessionDetailsSection>
      <AgentSessionDetailsSection title="Usage">
        <AgentSessionDetailsRow
          icon="i-lucide-coins"
          label="Estimated cost"
          :value="money(Number(run.usage.costUsd ?? 0))"
          :title="run.usage.costSource ? `List prices from ${run.usage.costSource}` : undefined"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-timer"
          label="Duration"
          :value="minutes(run.durationMs)"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-arrow-down-to-line"
          label="Input"
          :value="tokens(run.usage.inputTokens)"
        />
        <AgentSessionDetailsRow
          v-if="run.usage.cachedInputTokens"
          icon="i-lucide-database"
          label="Cached input"
          :value="tokens(run.usage.cachedInputTokens)"
        />
        <AgentSessionDetailsRow
          icon="i-lucide-arrow-up-from-line"
          label="Output"
          :value="tokens(run.usage.outputTokens)"
        />
      </AgentSessionDetailsSection>
      <AgentSessionDetailsSection>
        <AgentSessionDetailsRow
          icon="i-lucide-calendar"
          label="Started"
          :value="`${day(run.startedAt)} UTC`"
          class="text-muted"
        />
      </AgentSessionDetailsSection>
    </template>

    <template #surface-files>
      <div class="flex min-h-0 flex-1 flex-col">
        <div
          v-if="workspace"
          class="flex h-8 shrink-0 items-center gap-2 border-y border-default px-3 font-mono text-xs text-muted"
        >
          {{ workspace.ref }} · {{ workspace.revision.slice(0, 8) }}
        </div>
        <RunWorkspace
          v-if="workspace"
          :run-id="run.id"
          :workspace="workspace"
          :focus="focus"
        @pick="path => open({ path, line: 0 }, true)"
        />
        <p
          v-else
          class="px-4 py-6 text-sm text-muted"
        >
          {{ workspaceStatus === "error" ? "This run has no files in the Workspace." : "Loading the files…" }}
        </p>
      </div>
    </template>

    <template #surface-preview>
      <AppPreview
        :source="`/api/runs/${run.id}/files`"
        :snapshot="`/api/previews/runs/${run.id}/manifest.json`"
        :label="title"
      />
    </template>

    <template #surface-rubric>
      <RubricGradeView
        v-if="run.rubric"
        :grade="run.rubric"
        :rubric="project?.rubric"
        :compare="project?.reference"
        compare-label="Reference app"
        :origin="origin"
        :compare-origin="compareOrigin"
      />
    </template>

    <template #surface-probes>
      <div class="min-h-0 flex-1 overflow-y-auto border-t border-default px-3 py-3">
        <section
          v-for="group in layers"
          :key="group.layer"
          class="mb-4"
        >
          <h3 class="mb-1 flex h-8 items-center px-2.5 text-[11px] font-medium text-muted">
            {{ layerTitles[group.layer] }}
            <span class="ml-auto tabular-nums text-dimmed">{{ group.probes.filter(probe => probe.passed).length }}/{{ group.probes.length }}</span>
          </h3>
          <ul>
            <li
              v-for="probe in group.probes"
              :key="probe.id"
              class="flex gap-2.5 rounded-lg px-2.5 py-1.5 text-[13px] hover:bg-elevated/60"
            >
              <UIcon
                :name="probe.passed ? 'i-lucide-check' : 'i-lucide-x'"
                class="mt-0.5 size-4 shrink-0"
                :class="probe.passed ? 'text-muted' : 'text-error'"
              />
              <span class="min-w-0 flex-1">
                <InlineCode
                  :class="probe.passed ? 'text-default' : 'text-highlighted'"
                  :text="probe.title"
                />
                <span
                  v-if="probe.detail"
                  class="block font-mono text-xs text-dimmed"
                >{{ probe.detail }}</span>
              </span>
            </li>
          </ul>
        </section>
      </div>
    </template>

    <template #surface-summary>
      <div class="min-h-0 flex-1 overflow-y-auto border-t border-default px-6 py-5">
        <RunSummary
          v-if="summary"
          :markdown="summary"
        />
        <p
          v-else
          class="text-sm text-muted"
        >
          This run has no summary yet.
        </p>
      </div>
    </template>
  </AgentSession>
</template>
