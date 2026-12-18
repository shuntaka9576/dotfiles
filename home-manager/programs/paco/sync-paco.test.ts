import { afterEach, describe, expect, test } from "bun:test"
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { syncPaco } from "./sync-paco.ts"

const SEED_MANIFEST = '{"format":"paco-snippet-library"}'
const SEED_FOLDER_NAME = "seed-folder-templates.0000000000002-82a88830.json"
const SEED_FOLDER_JSON =
  '{"color":"#FF873D","createdAt":"1970-01-01T00:00:00.000Z","id":"seed-folder-templates","name":"定型文","rev":"0000000000002-82a88830","sortOrder":2,"writer":"Paco 1.0.3"}'
const SEED_NOTES_NAME = "seed-snippet-quick-notes.0000000000001-00000000.json"
const SEED_NOTES_JSON =
  '{"body":"## {{date}} メモ\\n- 話題：\\n- 決まったこと：\\n- 次のアクション：","createdAt":"1970-01-01T00:00:00.000Z","folderID":"seed-folder-templates","id":"seed-snippet-quick-notes","kind":"text","rev":"0000000000001-00000000","sortOrder":0,"title":"メモのひな形","writer":"Paco 1.0.3"}'
const SEED_THANKS_NAME = "seed-snippet-quick-thanks.0000000000001-00000000.json"
const SEED_THANKS_JSON =
  '{"body":"お世話になっております。ご確認よろしくお願いいたします。","createdAt":"1970-01-01T00:00:00.000Z","folderID":"seed-folder-templates","id":"seed-snippet-quick-thanks","kind":"text","rev":"0000000000001-00000000","sortOrder":1,"title":"よく使う挨拶","writer":"Paco 1.0.3"}'
const SEED_REVIEW_NAME = "seed-snippet-review-request.0000000000001-00000000.json"
const SEED_REVIEW_JSON =
  '{"body":"以下の内容を客観的にレビューしてください。\\n良い点と改善点を整理したうえで、より伝わりやすい表現があれば提案してください。","createdAt":"1970-01-01T00:00:00.000Z","folderID":"seed-folder-templates","id":"seed-snippet-review-request","kind":"text","rev":"0000000000001-00000000","sortOrder":2,"title":"レビュー依頼","writer":"Paco 1.0.3"}'

type Fixture = {
  rootDir: string
  sourcePath: string
  libraryDir: string
  foldersDir: string
  snippetsDir: string
  stateFilePath: string
  backupDir: string
}

const tempDirs: string[] = []

function createSeedFixture(): Fixture {
  const rootDir = mkdtempSync(join(tmpdir(), "paco-sync-fixture-"))
  tempDirs.push(rootDir)

  const sourcePath = join(rootDir, "snippets.toml")
  const libraryDir = join(rootDir, "library")
  const foldersDir = join(libraryDir, "folders")
  const snippetsDir = join(libraryDir, "snippets")
  const stateFilePath = join(rootDir, ".paco-sync-state.json")
  const backupDir = join(rootDir, ".paco-unmanaged-backups")

  mkdirSync(foldersDir, { recursive: true })
  mkdirSync(snippetsDir, { recursive: true })

  writeFileSync(join(libraryDir, "paco-library.json"), SEED_MANIFEST, "utf-8")
  writeFileSync(join(foldersDir, SEED_FOLDER_NAME), SEED_FOLDER_JSON, "utf-8")
  writeFileSync(join(snippetsDir, SEED_NOTES_NAME), SEED_NOTES_JSON, "utf-8")
  writeFileSync(join(snippetsDir, SEED_THANKS_NAME), SEED_THANKS_JSON, "utf-8")
  writeFileSync(join(snippetsDir, SEED_REVIEW_NAME), SEED_REVIEW_JSON, "utf-8")

  return {
    rootDir,
    sourcePath,
    libraryDir,
    foldersDir,
    snippetsDir,
    stateFilePath,
    backupDir,
  }
}

function buildToml(options?: {
  thanksEnabled?: boolean
  reviewEnabled?: boolean
  notesEnabled?: boolean
  articleBody?: string
  includeArticle?: boolean
  meetingEnabled?: boolean
  folderEnabled?: boolean
}): string {
  const thanksEnabled = options?.thanksEnabled ?? false
  const reviewEnabled = options?.reviewEnabled ?? false
  const notesEnabled = options?.notesEnabled ?? true
  const articleBody = options?.articleBody ?? "記事本文レビュー初版"
  const includeArticle = options?.includeArticle ?? true
  const meetingEnabled = options?.meetingEnabled ?? true
  const folderEnabled = options?.folderEnabled ?? true

  const blocks = [
    `[defaults]
writer = "Paco 1.0.3"
kind = "text"
created_at = "1970-01-01T00:00:00.000Z"

[[folders]]
id = "seed-folder-templates"
name = "定型文"
color = "#FF873D"
${folderEnabled ? "" : "enabled = false\n"}sort_order = 2
created_at = "1970-01-01T00:00:00.000Z"
rev = "0000000000002-82a88830"

[[snippets]]
id = "seed-snippet-quick-notes"
folder_id = "seed-folder-templates"
title = "メモのひな形"
${notesEnabled ? "" : "enabled = false\n"}sort_order = 0
created_at = "1970-01-01T00:00:00.000Z"
rev = "0000000000001-00000000"
body = '''
## {{date}} メモ
- 話題：
- 決まったこと：
- 次のアクション：
'''

[[snippets]]
id = "seed-snippet-quick-thanks"
folder_id = "seed-folder-templates"
title = "よく使う挨拶"
${thanksEnabled ? "" : "enabled = false\n"}sort_order = 1
created_at = "1970-01-01T00:00:00.000Z"
rev = "0000000000001-00000000"
body = "お世話になっております。ご確認よろしくお願いいたします。"

[[snippets]]
id = "seed-snippet-review-request"
folder_id = "seed-folder-templates"
title = "レビュー依頼"
${reviewEnabled ? "" : "enabled = false\n"}sort_order = 2
created_at = "1970-01-01T00:00:00.000Z"
rev = "0000000000001-00000000"
body = '''
以下の内容を客観的にレビューしてください。
良い点と改善点を整理したうえで、より伝わりやすい表現があれば提案してください。
'''`,
  ]

  if (includeArticle) {
    blocks.push(`[[snippets]]
id = "article-review"
folder_id = "seed-folder-templates"
title = "記事レビュー"
sort_order = 3
created_at = "2026-12-17T20:33:46.000Z"
body = '''
${articleBody}
'''`)
  }

  blocks.push(`[[snippets]]
id = "meeting-catchup"
folder_id = "seed-folder-templates"
title = "会議キャッチアップ"
${meetingEnabled ? "" : "enabled = false\n"}sort_order = 4
created_at = "2026-12-17T20:50:18.000Z"
body = '''
会議キャッチアップ本文
'''`)

  return `${blocks.join("\n\n")}\n`
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop()
    if (dir && existsSync(dir)) {
      rmSync(dir, { recursive: true, force: true })
    }
  }
})

describe("syncPaco isolated fixture lifecycle", () => {
  test("check previews additions and disabled removals without mutating, then sync applies idempotently", () => {
    const fixture = createSeedFixture()
    writeFileSync(fixture.sourcePath, buildToml(), "utf-8")

    const preview = syncPaco({ ...fixture, checkOnly: true, silent: true })
    expect(preview.hasChanges).toBe(true)
    expect(preview.stats.created).toBe(2)
    expect(preview.stats.removed).toBe(2)
    expect(preview.stats.unchanged).toBe(2)
    expect(preview.stats.disabled).toBe(2)
    expect(preview.actions.filter((a) => a.kind === "remove-disabled").map((a) => a.id)).toEqual([
      "seed-snippet-quick-thanks",
      "seed-snippet-review-request",
    ])
    expect(existsSync(join(fixture.snippetsDir, SEED_THANKS_NAME))).toBe(true)
    expect(existsSync(join(fixture.snippetsDir, SEED_REVIEW_NAME))).toBe(true)
    expect(existsSync(fixture.stateFilePath)).toBe(false)

    const applied = syncPaco({ ...fixture, silent: true })
    expect(applied.hasChanges).toBe(true)
    expect(readFileSync(join(fixture.foldersDir, SEED_FOLDER_NAME), "utf-8")).toBe(SEED_FOLDER_JSON)
    expect(readFileSync(join(fixture.snippetsDir, SEED_NOTES_NAME), "utf-8")).toBe(SEED_NOTES_JSON)
    expect(existsSync(join(fixture.snippetsDir, SEED_THANKS_NAME))).toBe(false)
    expect(existsSync(join(fixture.snippetsDir, SEED_REVIEW_NAME))).toBe(false)

    const articlePath = join(fixture.snippetsDir, "article-review.0000000000001-00000000.json")
    const meetingPath = join(fixture.snippetsDir, "meeting-catchup.0000000000001-00000000.json")
    expect(existsSync(articlePath)).toBe(true)
    expect(existsSync(meetingPath)).toBe(true)
    expect(readFileSync(articlePath, "utf-8").endsWith("\n")).toBe(false)

    const rerun = syncPaco({ ...fixture, silent: true })
    expect(rerun.hasChanges).toBe(false)
    expect(rerun.stats.unchanged).toBe(4)
    expect(rerun.stats.disabled).toBe(2)

    const cleanCheck = syncPaco({ ...fixture, checkOnly: true, silent: true })
    expect(cleanCheck.hasChanges).toBe(false)
  })

  test("update bumps rev and removes stale revision, then re-run is idempotent", () => {
    const fixture = createSeedFixture()
    writeFileSync(fixture.sourcePath, buildToml(), "utf-8")
    syncPaco({ ...fixture, silent: true })

    writeFileSync(fixture.sourcePath, buildToml({ articleBody: "記事本文レビュー改訂版" }), "utf-8")

    const preview = syncPaco({ ...fixture, checkOnly: true, silent: true })
    expect(preview.hasChanges).toBe(true)
    expect(preview.stats.updated).toBe(1)
    expect(preview.stats.removed).toBe(1)
    expect(
      preview.actions.some((a) => a.kind === "remove-stale" && a.id === "article-review"),
    ).toBe(true)

    const applied = syncPaco({ ...fixture, silent: true })
    expect(applied.stats.updated).toBe(1)
    expect(applied.stats.removed).toBe(1)

    const articleFiles = readdirSync(fixture.snippetsDir).filter((f) =>
      f.startsWith("article-review."),
    )
    expect(articleFiles).toHaveLength(1)
    expect(articleFiles[0]).toMatch(/^article-review\.0000000000002-[0-9a-f]{8}\.json$/)

    const parsed = JSON.parse(
      readFileSync(join(fixture.snippetsDir, articleFiles[0] ?? ""), "utf-8"),
    )
    expect(parsed.body).toBe("記事本文レビュー改訂版")

    const rerun = syncPaco({ ...fixture, silent: true })
    expect(rerun.hasChanges).toBe(false)
  })

  test("disable, re-enable (with bumped rev), and full removal from TOML", () => {
    const fixture = createSeedFixture()
    writeFileSync(fixture.sourcePath, buildToml(), "utf-8")
    syncPaco({ ...fixture, silent: true })

    // Disable meeting-catchup and re-enable seed-snippet-quick-thanks
    writeFileSync(
      fixture.sourcePath,
      buildToml({ meetingEnabled: false, thanksEnabled: true }),
      "utf-8",
    )

    const preview = syncPaco({ ...fixture, checkOnly: true, silent: true })
    expect(preview.hasChanges).toBe(true)
    expect(
      preview.actions.some((a) => a.kind === "remove-disabled" && a.id === "meeting-catchup"),
    ).toBe(true)
    expect(
      preview.actions.some((a) => a.kind === "create" && a.id === "seed-snippet-quick-thanks"),
    ).toBe(true)

    syncPaco({ ...fixture, silent: true })

    expect(
      readdirSync(fixture.snippetsDir).filter((f) => f.startsWith("meeting-catchup.")),
    ).toHaveLength(0)

    const thanksFiles = readdirSync(fixture.snippetsDir).filter((f) =>
      f.startsWith("seed-snippet-quick-thanks."),
    )
    expect(thanksFiles).toHaveLength(1)
    expect(thanksFiles[0]).toMatch(/^seed-snippet-quick-thanks\.0000000000002-[0-9a-f]{8}\.json$/)

    // Remove article-review from TOML completely
    writeFileSync(
      fixture.sourcePath,
      buildToml({ meetingEnabled: false, thanksEnabled: true, includeArticle: false }),
      "utf-8",
    )

    const deletePreview = syncPaco({ ...fixture, checkOnly: true, silent: true })
    expect(
      deletePreview.actions.some((a) => a.kind === "remove-deleted" && a.id === "article-review"),
    ).toBe(true)

    syncPaco({ ...fixture, silent: true })
    expect(
      readdirSync(fixture.snippetsDir).filter((f) => f.startsWith("article-review.")),
    ).toHaveLength(0)

    const rerun = syncPaco({ ...fixture, silent: true })
    expect(rerun.hasChanges).toBe(false)
  })

  test("preserves unmanaged and locally modified files by default, archives them on --backup-unmanaged, never touches outside library", () => {
    const fixture = createSeedFixture()
    writeFileSync(fixture.sourcePath, buildToml(), "utf-8")
    syncPaco({ ...fixture, silent: true })

    const outsidePath = join(fixture.rootDir, "outside-sentinel.json")
    writeFileSync(outsidePath, '{"keep":true}', "utf-8")

    const unmanagedName = "paco-local-only.0000000000001-deadbeef.json"
    const unmanagedJson =
      '{"body":"Paco側だけで作ったメモ","createdAt":"2026-12-17T20:55:00.000Z","folderID":"seed-folder-templates","id":"paco-local-only","kind":"text","rev":"0000000000001-deadbeef","sortOrder":9,"title":"ローカル限定","writer":"Paco 1.0.3"}'
    writeFileSync(join(fixture.snippetsDir, unmanagedName), unmanagedJson, "utf-8")

    // Simulate local edit in Paco on seed-snippet-quick-notes before disabling it in TOML
    const editedNotesJson = SEED_NOTES_JSON.replace("メモのひな形", "Paco上で手編集したタイトル")
    writeFileSync(join(fixture.snippetsDir, SEED_NOTES_NAME), editedNotesJson, "utf-8")
    writeFileSync(fixture.sourcePath, buildToml({ notesEnabled: false }), "utf-8")

    const preserved = syncPaco({ ...fixture, silent: true })
    expect(preserved.stats.unmanaged).toBe(2)
    expect(existsSync(join(fixture.snippetsDir, unmanagedName))).toBe(true)
    expect(existsSync(join(fixture.snippetsDir, SEED_NOTES_NAME))).toBe(true)
    expect(readFileSync(outsidePath, "utf-8")).toBe('{"keep":true}')

    const archived = syncPaco({
      ...fixture,
      backupUnmanaged: true,
      timestamp: "2026-12-18T00-00-00-000Z",
      silent: true,
    })
    expect(archived.stats.backedUp).toBe(2)
    expect(existsSync(join(fixture.snippetsDir, unmanagedName))).toBe(false)
    expect(existsSync(join(fixture.snippetsDir, SEED_NOTES_NAME))).toBe(false)

    const backedUpUnmanaged = join(
      fixture.backupDir,
      "2026-12-18T00-00-00-000Z",
      "snippets",
      unmanagedName,
    )
    const backedUpNotes = join(
      fixture.backupDir,
      "2026-12-18T00-00-00-000Z",
      "snippets",
      SEED_NOTES_NAME,
    )
    expect(readFileSync(backedUpUnmanaged, "utf-8")).toBe(unmanagedJson)
    expect(readFileSync(backedUpNotes, "utf-8")).toBe(editedNotesJson)
    expect(readFileSync(outsidePath, "utf-8")).toBe('{"keep":true}')
  })

  test("rejects enabled snippet referencing disabled folder", () => {
    const fixture = createSeedFixture()
    writeFileSync(fixture.sourcePath, buildToml({ folderEnabled: false }), "utf-8")
    expect(() => syncPaco({ ...fixture, silent: true })).toThrow(
      /cannot reference disabled folder_id/,
    )
  })
})
