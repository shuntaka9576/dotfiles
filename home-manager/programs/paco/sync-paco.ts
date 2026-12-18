import { createHash } from "node:crypto"
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  unlinkSync,
  writeFileSync,
} from "node:fs"
import { dirname, resolve, sep } from "node:path"

const ID_PATTERN = /^[A-Za-z0-9_-]+$/
const REV_PATTERN = /^(\d{13})-([0-9a-f]{8})$/
const FILE_PATTERN = /^(.+)\.(\d{13}-[0-9a-f]{8})\.json$/
const INITIAL_REV = "0000000000001-00000000"
const MANIFEST_JSON = '{"format":"paco-snippet-library"}'

type Defaults = {
  writer: string
  kind: string
  createdAt: string
}

type FolderInput = {
  id: string
  name: string
  color: string
  enabled: boolean
  sortOrder?: number
  createdAt: string
  rev?: string
  writer: string
}

type SnippetInput = {
  id: string
  folderID?: string
  title: string
  body: string
  enabled: boolean
  kind: string
  sortOrder?: number
  createdAt: string
  rev?: string
  writer: string
}

type ExistingFile = {
  id: string
  rev: string
  fileName: string
  filePath: string
}

type StateEntry = {
  active: boolean
  rev: string
  contentHash: string
}

type SyncState = {
  version: 1
  folders: Record<string, StateEntry>
  snippets: Record<string, StateEntry>
}

export type SyncStats = {
  created: number
  updated: number
  unchanged: number
  disabled: number
  removed: number
  backedUp: number
  unmanaged: number
}

export type SyncActionKind =
  | "manifest"
  | "create"
  | "update"
  | "remove-stale"
  | "remove-disabled"
  | "remove-deleted"
  | "backup-unmanaged"
  | "preserve-unmanaged"

export type SyncAction = {
  kind: SyncActionKind
  collection: "manifest" | "folders" | "snippets"
  id?: string
  fileName: string
  backupPath?: string
  reason?: string
}

export type SyncOptions = {
  sourcePath: string
  libraryDir: string
  stateFilePath: string
  backupDir: string
  checkOnly?: boolean
  backupUnmanaged?: boolean
  silent?: boolean
  timestamp?: string
}

export type SyncResult = {
  stats: SyncStats
  actions: SyncAction[]
  hasChanges: boolean
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
}

function assertRecord(value: unknown, label: string): Record<string, unknown> {
  if (!isRecord(value)) {
    throw new Error(`[paco] Expected table/object for ${label}`)
  }
  return value
}

function assertString(value: unknown, label: string): string {
  if (typeof value !== "string") {
    throw new Error(`[paco] Expected string for ${label}`)
  }
  return value
}

function assertNonEmptyString(value: unknown, label: string): string {
  const str = assertString(value, label)
  if (str.length === 0) {
    throw new Error(`[paco] Expected non-empty string for ${label}`)
  }
  return str
}

function assertOptionalString(value: unknown, label: string): string | undefined {
  if (value === undefined) return undefined
  return assertNonEmptyString(value, label)
}

function assertOptionalInteger(value: unknown, label: string): number | undefined {
  if (value === undefined) return undefined
  if (typeof value !== "number" || !Number.isInteger(value)) {
    throw new Error(`[paco] Expected integer for ${label}`)
  }
  return value
}

function assertOptionalBoolean(value: unknown, label: string): boolean | undefined {
  if (value === undefined) return undefined
  if (typeof value !== "boolean") {
    throw new Error(`[paco] Expected boolean for ${label}`)
  }
  return value
}

function assertValidId(id: string, label: string): string {
  if (!ID_PATTERN.test(id)) {
    throw new Error(`[paco] Invalid id "${id}" at ${label} (allowed: A-Z, a-z, 0-9, _, -)`)
  }
  return id
}

function assertOptionalRev(value: unknown, label: string): string | undefined {
  const rev = assertOptionalString(value, label)
  if (rev !== undefined && !REV_PATTERN.test(rev)) {
    throw new Error(`[paco] Invalid rev "${rev}" at ${label} (expected 13 digits + "-" + 8 hex)`)
  }
  return rev
}

function assertWithinDir(targetPath: string, rootDir: string): void {
  const resolvedRoot = resolve(rootDir)
  const resolvedTarget = resolve(targetPath)
  if (!resolvedTarget.startsWith(`${resolvedRoot}${sep}`)) {
    throw new Error(`[paco] Refusing to access path outside library boundary: ${resolvedTarget}`)
  }
}

function sha256(text: string): string {
  return createHash("sha256").update(text).digest("hex")
}

function canonicalJson(record: Record<string, unknown>): string {
  const sorted: Record<string, unknown> = {}
  const keys = Object.keys(record).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
  for (const key of keys) {
    const value = record[key]
    if (value !== undefined) {
      sorted[key] = value
    }
  }
  return JSON.stringify(sorted)
}

function stripRev(record: Record<string, unknown>): Record<string, unknown> {
  const result: Record<string, unknown> = {}
  for (const [key, value] of Object.entries(record)) {
    if (key !== "rev") {
      result[key] = value
    }
  }
  return result
}

function maxRev(a: string, b: string | undefined): string {
  if (b === undefined) return a
  return a >= b ? a : b
}

function bumpRev(previousRev: string, baseJson: string): string {
  const counterStr = previousRev.match(REV_PATTERN)?.[1]
  const nextCounter = counterStr
    ? (BigInt(counterStr) + 1n).toString().padStart(13, "0")
    : "0000000000002"
  const hash = sha256(baseJson).slice(0, 8)
  return `${nextCounter}-${hash}`
}

function readExistingBaseHash(filePath: string): string | undefined {
  try {
    const raw = readFileSync(filePath, "utf-8")
    const parsed: unknown = JSON.parse(raw)
    if (!isRecord(parsed)) return undefined
    return sha256(canonicalJson(stripRev(parsed)))
  } catch {
    return undefined
  }
}

function loadState(stateFilePath: string): SyncState {
  const empty: SyncState = { version: 1, folders: {}, snippets: {} }
  if (!existsSync(stateFilePath)) return empty

  const raw = readFileSync(stateFilePath, "utf-8")
  const parsed: unknown = JSON.parse(raw)
  if (!isRecord(parsed) || parsed.version !== 1) {
    throw new Error(`[paco] Unsupported sync state format in ${stateFilePath}`)
  }

  const parseEntries = (input: unknown, label: string): Record<string, StateEntry> => {
    if (input === undefined) return {}
    const record = assertRecord(input, label)
    const result: Record<string, StateEntry> = {}
    for (const [id, entryValue] of Object.entries(record)) {
      const entry = assertRecord(entryValue, `${label}.${id}`)
      result[id] = {
        active: assertOptionalBoolean(entry.active, `${label}.${id}.active`) ?? true,
        rev: assertNonEmptyString(entry.rev, `${label}.${id}.rev`),
        contentHash: assertNonEmptyString(entry.contentHash, `${label}.${id}.contentHash`),
      }
    }
    return result
  }

  return {
    version: 1,
    folders: parseEntries(parsed.folders, "state.folders"),
    snippets: parseEntries(parsed.snippets, "state.snippets"),
  }
}

function saveState(stateFilePath: string, state: SyncState): void {
  const parentDir = dirname(stateFilePath)
  if (!existsSync(parentDir)) {
    mkdirSync(parentDir, { recursive: true })
  }
  const sortMap = (map: Record<string, StateEntry>): Record<string, StateEntry> => {
    const sorted: Record<string, StateEntry> = {}
    for (const key of Object.keys(map).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))) {
      const entry = map[key]
      if (entry) {
        sorted[key] = entry
      }
    }
    return sorted
  }
  const normalized: SyncState = {
    version: 1,
    folders: sortMap(state.folders),
    snippets: sortMap(state.snippets),
  }
  writeFileSync(stateFilePath, `${JSON.stringify(normalized, null, 2)}\n`, "utf-8")
}

function scanExistingFiles(dir: string): Map<string, ExistingFile[]> {
  const grouped = new Map<string, ExistingFile[]>()
  if (!existsSync(dir)) return grouped

  for (const fileName of readdirSync(dir)) {
    if (fileName.startsWith(".")) continue
    const match = fileName.match(FILE_PATTERN)
    if (!match) continue

    const [, id, rev] = match
    if (!id || !rev) continue
    const entry: ExistingFile = {
      id,
      rev,
      fileName,
      filePath: resolve(dir, fileName),
    }
    const list = grouped.get(id)
    if (list) {
      list.push(entry)
    } else {
      grouped.set(id, [entry])
    }
  }

  for (const list of grouped.values()) {
    list.sort((a, b) => (a.rev > b.rev ? -1 : a.rev < b.rev ? 1 : 0))
  }

  return grouped
}

function resolveActiveRev(
  payloadWithoutRev: Record<string, unknown>,
  explicitRev: string | undefined,
  existingEntries: ExistingFile[] | undefined,
  prevState: StateEntry | undefined,
): string {
  const desiredBaseJson = canonicalJson(payloadWithoutRev)
  const desiredBaseHash = sha256(desiredBaseJson)

  if (existingEntries && existingEntries.length > 0) {
    const latest = existingEntries[0]
    if (latest) {
      const existingBaseHash = readExistingBaseHash(latest.filePath)
      if (existingBaseHash === desiredBaseHash) {
        if (explicitRev !== undefined && explicitRev > latest.rev) {
          return explicitRev
        }
        return latest.rev
      }

      const highestRev = maxRev(latest.rev, prevState?.rev)
      if (explicitRev !== undefined && explicitRev > highestRev) {
        return explicitRev
      }
      return bumpRev(highestRev, desiredBaseJson)
    }
  }

  if (prevState && !prevState.active) {
    if (explicitRev !== undefined && explicitRev > prevState.rev) {
      return explicitRev
    }
    return bumpRev(prevState.rev, desiredBaseJson)
  }

  return explicitRev ?? INITIAL_REV
}

function parseSource(sourcePath: string): {
  folders: FolderInput[]
  snippets: SnippetInput[]
} {
  const rawToml = readFileSync(sourcePath, "utf-8")
  const parsed: unknown = Bun.TOML.parse(rawToml)
  const root = assertRecord(parsed, "root")

  const rawDefaults = root.defaults !== undefined ? assertRecord(root.defaults, "defaults") : {}
  const defaults: Defaults = {
    writer: assertOptionalString(rawDefaults.writer, "defaults.writer") ?? "Paco 1.0.3",
    kind: assertOptionalString(rawDefaults.kind, "defaults.kind") ?? "text",
    createdAt:
      assertOptionalString(rawDefaults.created_at, "defaults.created_at") ??
      "1970-01-01T00:00:00.000Z",
  }

  const rawFolders = root.folders ?? []
  if (!Array.isArray(rawFolders)) {
    throw new Error("[paco] Expected array for folders")
  }

  const folderMap = new Map<string, FolderInput>()
  const folders: FolderInput[] = []
  for (let i = 0; i < rawFolders.length; i++) {
    const label = `folders[${i}]`
    const item = assertRecord(rawFolders[i], label)
    const id = assertValidId(assertNonEmptyString(item.id, `${label}.id`), `${label}.id`)
    if (folderMap.has(id)) {
      throw new Error(`[paco] Duplicate folder id "${id}"`)
    }

    const folder: FolderInput = {
      id,
      name: assertNonEmptyString(item.name, `${label}.name`),
      color: assertNonEmptyString(item.color, `${label}.color`),
      enabled: assertOptionalBoolean(item.enabled, `${label}.enabled`) ?? true,
      sortOrder: assertOptionalInteger(item.sort_order, `${label}.sort_order`),
      createdAt: assertOptionalString(item.created_at, `${label}.created_at`) ?? defaults.createdAt,
      rev: assertOptionalRev(item.rev, `${label}.rev`),
      writer: assertOptionalString(item.writer, `${label}.writer`) ?? defaults.writer,
    }
    folderMap.set(id, folder)
    folders.push(folder)
  }

  const rawSnippets = root.snippets ?? []
  if (!Array.isArray(rawSnippets)) {
    throw new Error("[paco] Expected array for snippets")
  }

  const snippetIds = new Set<string>()
  const snippets: SnippetInput[] = []
  for (let i = 0; i < rawSnippets.length; i++) {
    const label = `snippets[${i}]`
    const item = assertRecord(rawSnippets[i], label)
    const id = assertValidId(assertNonEmptyString(item.id, `${label}.id`), `${label}.id`)
    if (snippetIds.has(id)) {
      throw new Error(`[paco] Duplicate snippet id "${id}"`)
    }
    snippetIds.add(id)

    const enabled = assertOptionalBoolean(item.enabled, `${label}.enabled`) ?? true
    const folderID = assertOptionalString(item.folder_id, `${label}.folder_id`)
    if (folderID !== undefined) {
      const targetFolder = folderMap.get(folderID)
      if (!targetFolder) {
        throw new Error(`[paco] Unknown folder_id "${folderID}" in ${label}`)
      }
      if (enabled && !targetFolder.enabled) {
        throw new Error(
          `[paco] Enabled snippet "${id}" cannot reference disabled folder_id "${folderID}"`,
        )
      }
    }

    const rawBody = assertString(item.body, `${label}.body`)
    const preserveTrailingNewline =
      assertOptionalBoolean(item.preserve_trailing_newline, `${label}.preserve_trailing_newline`) ??
      false
    const body = preserveTrailingNewline ? rawBody : rawBody.replace(/\n$/, "")

    snippets.push({
      id,
      folderID,
      title: assertNonEmptyString(item.title, `${label}.title`),
      body,
      enabled,
      kind: assertOptionalString(item.kind, `${label}.kind`) ?? defaults.kind,
      sortOrder: assertOptionalInteger(item.sort_order, `${label}.sort_order`),
      createdAt: assertOptionalString(item.created_at, `${label}.created_at`) ?? defaults.createdAt,
      rev: assertOptionalRev(item.rev, `${label}.rev`),
      writer: assertOptionalString(item.writer, `${label}.writer`) ?? defaults.writer,
    })
  }

  return { folders, snippets }
}

function assignFolderSortOrders(folders: FolderInput[]): number[] {
  const used = new Set<number>()
  for (const folder of folders) {
    if (folder.sortOrder !== undefined) {
      if (used.has(folder.sortOrder)) {
        throw new Error(`[paco] Duplicate folder sort_order ${folder.sortOrder}`)
      }
      used.add(folder.sortOrder)
    }
  }

  const assigned: number[] = []
  let next = 0
  for (const folder of folders) {
    if (folder.sortOrder !== undefined) {
      assigned.push(folder.sortOrder)
    } else {
      while (used.has(next)) next++
      used.add(next)
      assigned.push(next)
      next++
    }
  }
  return assigned
}

function assignSnippetSortOrders(snippets: SnippetInput[]): number[] {
  const usedByFolder = new Map<string, Set<number>>()
  for (const snippet of snippets) {
    const key = snippet.folderID ?? ""
    let used = usedByFolder.get(key)
    if (!used) {
      used = new Set<number>()
      usedByFolder.set(key, used)
    }
    if (snippet.sortOrder !== undefined) {
      if (used.has(snippet.sortOrder)) {
        throw new Error(
          `[paco] Duplicate snippet sort_order ${snippet.sortOrder} in folder "${key || "(none)"}"`,
        )
      }
      used.add(snippet.sortOrder)
    }
  }

  const nextByFolder = new Map<string, number>()
  const assigned: number[] = []
  for (const snippet of snippets) {
    const key = snippet.folderID ?? ""
    const used = usedByFolder.get(key) ?? new Set<number>()
    if (snippet.sortOrder !== undefined) {
      assigned.push(snippet.sortOrder)
    } else {
      let next = nextByFolder.get(key) ?? 0
      while (used.has(next)) next++
      used.add(next)
      assigned.push(next)
      nextByFolder.set(key, next + 1)
    }
  }
  return assigned
}

function validateGeneratedJson(json: string, expectedId: string, expectedRev: string): void {
  const parsed: unknown = JSON.parse(json)
  if (!isRecord(parsed) || parsed.id !== expectedId || parsed.rev !== expectedRev) {
    throw new Error(`[paco] Generated JSON failed validation for ${expectedId}.${expectedRev}.json`)
  }
}

function backupAndRemoveFile(
  entry: ExistingFile,
  libraryDir: string,
  backupRoot: string,
  collection: "folders" | "snippets",
  checkOnly: boolean,
): string {
  assertWithinDir(entry.filePath, libraryDir)
  const backupTargetDir = resolve(backupRoot, collection)
  const backupPath = resolve(backupTargetDir, entry.fileName)
  if (!checkOnly) {
    if (!existsSync(backupTargetDir)) {
      mkdirSync(backupTargetDir, { recursive: true })
    }
    copyFileSync(entry.filePath, backupPath)
    const originalBytes = readFileSync(entry.filePath)
    const backupBytes = readFileSync(backupPath)
    if (!originalBytes.equals(backupBytes)) {
      throw new Error(`[paco] Backup verification failed for ${entry.fileName}`)
    }
    unlinkSync(entry.filePath)
  }
  return backupPath
}

type CollectionItem = {
  id: string
  enabled: boolean
  payloadWithoutRev: Record<string, unknown>
  explicitRev?: string
}

function syncCollection(
  collection: "folders" | "snippets",
  libraryDir: string,
  dir: string,
  items: CollectionItem[],
  prevCollectionState: Record<string, StateEntry>,
  nextCollectionState: Record<string, StateEntry>,
  options: {
    checkOnly: boolean
    backupUnmanaged: boolean
    backupRunDir: string
    log: (message: string) => void
    warn: (message: string) => void
  },
  stats: SyncStats,
  actions: SyncAction[],
): void {
  assertWithinDir(dir, libraryDir)
  if (!options.checkOnly && !existsSync(dir)) {
    mkdirSync(dir, { recursive: true })
  }

  const existingById = scanExistingFiles(dir)
  const knownTomlIds = new Set<string>()

  for (const item of items) {
    knownTomlIds.add(item.id)
    const existingEntries = existingById.get(item.id)
    const prevState = prevCollectionState[item.id]
    const desiredBaseJson = canonicalJson(item.payloadWithoutRev)
    const desiredBaseHash = sha256(desiredBaseJson)

    if (!item.enabled) {
      stats.disabled++
      if (existingEntries && existingEntries.length > 0) {
        let highestRev = prevState?.rev
        for (const entry of existingEntries) {
          highestRev = maxRev(entry.rev, highestRev)
          const entryBaseHash = readExistingBaseHash(entry.filePath)
          const isRecoverable =
            entryBaseHash === desiredBaseHash ||
            (prevState !== undefined && entryBaseHash === prevState.contentHash)

          if (isRecoverable) {
            stats.removed++
            actions.push({
              kind: "remove-disabled",
              collection,
              id: item.id,
              fileName: entry.fileName,
              reason: "enabled=false in snippets.toml",
            })
            options.log(
              `[paco] ${options.checkOnly ? "Would remove disabled" : "Removed disabled"} ${collection}/${entry.fileName}`,
            )
            if (!options.checkOnly) {
              assertWithinDir(entry.filePath, libraryDir)
              unlinkSync(entry.filePath)
            }
          } else if (options.backupUnmanaged) {
            const backupPath = backupAndRemoveFile(
              entry,
              libraryDir,
              options.backupRunDir,
              collection,
              options.checkOnly,
            )
            stats.backedUp++
            actions.push({
              kind: "backup-unmanaged",
              collection,
              id: item.id,
              fileName: entry.fileName,
              backupPath,
              reason: "locally modified disabled item",
            })
            options.log(
              `[paco] ${options.checkOnly ? "Would back up" : "Backed up"} modified disabled file ${collection}/${entry.fileName} -> ${backupPath}`,
            )
          } else {
            stats.unmanaged++
            actions.push({
              kind: "preserve-unmanaged",
              collection,
              id: item.id,
              fileName: entry.fileName,
              reason: "locally modified disabled item",
            })
            options.warn(
              `[paco] Preserved locally modified disabled file (pass --backup-unmanaged to archive): ${collection}/${entry.fileName}`,
            )
          }
        }
        nextCollectionState[item.id] = {
          active: false,
          rev: highestRev ?? item.explicitRev ?? INITIAL_REV,
          contentHash: desiredBaseHash,
        }
      } else if (prevState) {
        nextCollectionState[item.id] = {
          active: false,
          rev: prevState.rev,
          contentHash: desiredBaseHash,
        }
      } else if (item.explicitRev !== undefined) {
        nextCollectionState[item.id] = {
          active: false,
          rev: item.explicitRev,
          contentHash: desiredBaseHash,
        }
      }
      continue
    }

    const rev = resolveActiveRev(
      item.payloadWithoutRev,
      item.explicitRev,
      existingEntries,
      prevState,
    )
    const finalJson = canonicalJson({ ...item.payloadWithoutRev, rev })
    validateGeneratedJson(finalJson, item.id, rev)

    const targetName = `${item.id}.${rev}.json`
    const targetPath = resolve(dir, targetName)
    assertWithinDir(targetPath, libraryDir)
    const targetExists = existsSync(targetPath)
    const currentContent = targetExists ? readFileSync(targetPath, "utf-8") : undefined

    if (currentContent === finalJson) {
      stats.unchanged++
    } else {
      const isUpdate = targetExists || (existingEntries !== undefined && existingEntries.length > 0)
      if (isUpdate) {
        stats.updated++
        actions.push({ kind: "update", collection, id: item.id, fileName: targetName })
        options.log(
          `[paco] ${options.checkOnly ? "Would update" : "Updated"} ${collection}/${targetName}`,
        )
      } else {
        stats.created++
        actions.push({ kind: "create", collection, id: item.id, fileName: targetName })
        options.log(
          `[paco] ${options.checkOnly ? "Would create" : "Created"} ${collection}/${targetName}`,
        )
      }
      if (!options.checkOnly) {
        writeFileSync(targetPath, finalJson, "utf-8")
      }
    }

    if (existingEntries) {
      for (const entry of existingEntries) {
        if (entry.rev !== rev) {
          stats.removed++
          actions.push({
            kind: "remove-stale",
            collection,
            id: item.id,
            fileName: entry.fileName,
          })
          options.log(
            `[paco] ${options.checkOnly ? "Would remove stale revision" : "Removed stale revision"} ${collection}/${entry.fileName}`,
          )
          if (!options.checkOnly) {
            assertWithinDir(entry.filePath, libraryDir)
            unlinkSync(entry.filePath)
          }
        }
      }
    }

    nextCollectionState[item.id] = {
      active: true,
      rev,
      contentHash: desiredBaseHash,
    }
  }

  for (const [id, entries] of existingById.entries()) {
    if (knownTomlIds.has(id)) continue
    const prevState = prevCollectionState[id]

    for (const entry of entries) {
      const entryBaseHash = readExistingBaseHash(entry.filePath)
      const isManagedUnmodified =
        prevState !== undefined &&
        prevState.active &&
        prevState.rev === entry.rev &&
        entryBaseHash !== undefined &&
        entryBaseHash === prevState.contentHash

      if (isManagedUnmodified) {
        stats.removed++
        actions.push({
          kind: "remove-deleted",
          collection,
          id,
          fileName: entry.fileName,
          reason: "removed from snippets.toml",
        })
        options.log(
          `[paco] ${options.checkOnly ? "Would remove deleted" : "Removed deleted"} ${collection}/${entry.fileName}`,
        )
        if (!options.checkOnly) {
          assertWithinDir(entry.filePath, libraryDir)
          unlinkSync(entry.filePath)
        }
        nextCollectionState[id] = {
          active: false,
          rev: entry.rev,
          contentHash: prevState.contentHash,
        }
      } else if (options.backupUnmanaged) {
        const backupPath = backupAndRemoveFile(
          entry,
          libraryDir,
          options.backupRunDir,
          collection,
          options.checkOnly,
        )
        stats.backedUp++
        actions.push({
          kind: "backup-unmanaged",
          collection,
          id,
          fileName: entry.fileName,
          backupPath,
          reason: "unmanaged file not in snippets.toml",
        })
        options.log(
          `[paco] ${options.checkOnly ? "Would back up" : "Backed up"} unmanaged file ${collection}/${entry.fileName} -> ${backupPath}`,
        )
      } else {
        stats.unmanaged++
        actions.push({
          kind: "preserve-unmanaged",
          collection,
          id,
          fileName: entry.fileName,
          reason: "unmanaged file not in snippets.toml",
        })
        options.warn(
          `[paco] Unmanaged file preserved (pass --backup-unmanaged to archive): ${collection}/${entry.fileName}`,
        )
      }
    }
  }

  for (const [id, prevEntry] of Object.entries(prevCollectionState)) {
    if (!(id in nextCollectionState) && !prevEntry.active) {
      nextCollectionState[id] = prevEntry
    }
  }
}

export function syncPaco(options: SyncOptions): SyncResult {
  const checkOnly = options.checkOnly ?? false
  const backupUnmanaged = options.backupUnmanaged ?? false
  const log = options.silent ? () => {} : (message: string) => console.log(message)
  const warn = options.silent ? () => {} : (message: string) => console.warn(message)

  const libraryDir = resolve(options.libraryDir)
  const foldersDir = resolve(libraryDir, "folders")
  const snippetsDir = resolve(libraryDir, "snippets")
  const manifestPath = resolve(libraryDir, "paco-library.json")
  const timestamp = options.timestamp ?? new Date().toISOString().replace(/[:.]/g, "-")
  const backupRunDir = resolve(options.backupDir, timestamp)

  const { folders, snippets } = parseSource(options.sourcePath)
  const folderOrders = assignFolderSortOrders(folders)
  const snippetOrders = assignSnippetSortOrders(snippets)
  const prevState = loadState(options.stateFilePath)
  const nextState: SyncState = { version: 1, folders: {}, snippets: {} }

  const stats: SyncStats = {
    created: 0,
    updated: 0,
    unchanged: 0,
    disabled: 0,
    removed: 0,
    backedUp: 0,
    unmanaged: 0,
  }
  const actions: SyncAction[] = []

  if (!checkOnly && !existsSync(libraryDir)) {
    mkdirSync(libraryDir, { recursive: true })
  }

  assertWithinDir(manifestPath, libraryDir)
  const currentManifest = existsSync(manifestPath) ? readFileSync(manifestPath, "utf-8") : undefined
  if (currentManifest !== MANIFEST_JSON) {
    if (currentManifest === undefined) {
      stats.created++
    } else {
      stats.updated++
    }
    actions.push({ kind: "manifest", collection: "manifest", fileName: "paco-library.json" })
    log(`[paco] ${checkOnly ? "Would write" : "Wrote"} paco-library.json`)
    if (!checkOnly) {
      writeFileSync(manifestPath, MANIFEST_JSON, "utf-8")
    }
  }

  syncCollection(
    "folders",
    libraryDir,
    foldersDir,
    folders.map((folder, index) => ({
      id: folder.id,
      enabled: folder.enabled,
      explicitRev: folder.rev,
      payloadWithoutRev: {
        color: folder.color,
        createdAt: folder.createdAt,
        id: folder.id,
        name: folder.name,
        sortOrder: folderOrders[index],
        writer: folder.writer,
      },
    })),
    prevState.folders,
    nextState.folders,
    { checkOnly, backupUnmanaged, backupRunDir, log, warn },
    stats,
    actions,
  )

  syncCollection(
    "snippets",
    libraryDir,
    snippetsDir,
    snippets.map((snippet, index) => ({
      id: snippet.id,
      enabled: snippet.enabled,
      explicitRev: snippet.rev,
      payloadWithoutRev: {
        body: snippet.body,
        createdAt: snippet.createdAt,
        folderID: snippet.folderID,
        id: snippet.id,
        kind: snippet.kind,
        sortOrder: snippetOrders[index],
        title: snippet.title,
        writer: snippet.writer,
      },
    })),
    prevState.snippets,
    nextState.snippets,
    { checkOnly, backupUnmanaged, backupRunDir, log, warn },
    stats,
    actions,
  )

  if (!checkOnly) {
    saveState(options.stateFilePath, nextState)
  }

  log(
    `[paco] Done (created: ${stats.created}, updated: ${stats.updated}, unchanged: ${stats.unchanged}, disabled: ${stats.disabled}, removed: ${stats.removed}, backedUp: ${stats.backedUp}, unmanaged: ${stats.unmanaged})`,
  )

  const hasChanges =
    stats.created > 0 || stats.updated > 0 || stats.removed > 0 || stats.backedUp > 0

  return { stats, actions, hasChanges }
}

function parseCliArgs(argv: string[]): SyncOptions {
  const pacoDir = import.meta.dir
  let sourcePath = resolve(pacoDir, "snippets.toml")
  let libraryDir = resolve(pacoDir, "library")
  let stateFilePath = resolve(pacoDir, ".paco-sync-state.json")
  let backupDir = resolve(pacoDir, ".paco-unmanaged-backups")
  let checkOnly = false
  let backupUnmanaged = false

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]
    if (arg === "--check") {
      checkOnly = true
    } else if (arg === "--backup-unmanaged") {
      backupUnmanaged = true
    } else if (arg === "--source") {
      const value = argv[++i]
      if (!value) throw new Error("[paco] Missing value for --source")
      sourcePath = resolve(value)
    } else if (arg === "--library-dir") {
      const value = argv[++i]
      if (!value) throw new Error("[paco] Missing value for --library-dir")
      libraryDir = resolve(value)
    } else if (arg === "--state-file") {
      const value = argv[++i]
      if (!value) throw new Error("[paco] Missing value for --state-file")
      stateFilePath = resolve(value)
    } else if (arg === "--backup-dir") {
      const value = argv[++i]
      if (!value) throw new Error("[paco] Missing value for --backup-dir")
      backupDir = resolve(value)
    } else {
      throw new Error(`[paco] Unknown argument: ${arg}`)
    }
  }

  return {
    sourcePath,
    libraryDir,
    stateFilePath,
    backupDir,
    checkOnly,
    backupUnmanaged,
  }
}

function main(): void {
  const options = parseCliArgs(process.argv.slice(2))
  const result = syncPaco(options)
  if (options.checkOnly && result.hasChanges) {
    process.exit(1)
  }
}

if (import.meta.main) {
  main()
}
