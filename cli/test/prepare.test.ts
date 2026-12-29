import assert from "node:assert/strict"
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises"
import { basename, delimiter, join } from "node:path"
import { test } from "node:test"
import { tasksRoot } from "../lib/paths.ts"

test("concurrent working copies share a fixture install, retry failures and keep edits private", async (t) => {
  const root = await mkdtemp(join(tasksRoot, "test-prepare-"))
  t.after(() => rm(root, { recursive: true, force: true }))
  const fixture = join(root, "fixture")
  const task = basename(root)
  const work = Array.from({ length: 10 }, (_, i) => join(root, String(i)))
  for (const dir of [fixture, ...work]) {
    await mkdir(dir)
    await writeFile(join(dir, "package.json"), "{}")
  }

  // Stub the install command before prepare.ts resolves its cache directory.
  const { HOME, PATH } = process.env
  t.after(() => {
    process.env.PATH = PATH
    process.env.HOME = HOME
  })
  await writeFile(join(root, "heavy"), `#!/bin/sh
echo install >> "$HOME/attempts"
if [ ! -f "$HOME/ready" ]; then exit 1; fi
mkdir -p node_modules
echo original > node_modules/.modules.yaml
`, { mode: 0o755 })
  process.env.HOME = root
  process.env.PATH = root + delimiter + PATH
  const { installDependencies } = await import("../lib/prepare.ts")
  const copy = (dir: string) => installDependencies(task, dir)
  const failed = await Promise.allSettled(work.map(copy))
  assert.ok(failed.every(result => result.status === "rejected"))
  assert.equal(await readFile(join(root, "attempts"), "utf8"), "install\n")

  await writeFile(join(root, "ready"), "")
  assert.deepEqual(await Promise.all(work.map(copy)), work.map(() => "cache"))
  const modules = (dir: string) => join(dir, "node_modules/.modules.yaml")
  await writeFile(modules(work[0]!), "edited")
  for (const dir of work.slice(1)) assert.equal(await readFile(modules(dir), "utf8"), "original\n")
  assert.equal(await copy(work[0]!), "cache")
  assert.equal(await readFile(modules(work[0]!), "utf8"), "original\n")
  assert.equal(await readFile(join(root, "attempts"), "utf8"), "install\ninstall\n")
})
