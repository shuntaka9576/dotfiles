import { existsSync, mkdirSync, readFileSync, writeFileSync } from "fs"
import { applyEdits, modify as modifyJsonc } from "jsonc-parser"
import { dirname, resolve } from "path"

const HOME = process.env.HOME!
const DOTFILES = `${HOME}/dotfiles`

const mcpCodePath = resolve(DOTFILES, "home-manager/programs/agent/mcp/.mcp-code.json")
const mcpCode = JSON.parse(readFileSync(mcpCodePath, "utf-8"))

// --- Claude Code ---
// ~/.config/claude/.claude.json に mcpServers をマージ
const claudeJsonPath = `${HOME}/.config/claude/.claude.json`
if (existsSync(claudeJsonPath)) {
  const claudeJson = JSON.parse(readFileSync(claudeJsonPath, "utf-8"))
  delete claudeJson.mcpServers
  const merged = { ...claudeJson, ...mcpCode }
  writeFileSync(claudeJsonPath, JSON.stringify(merged, null, 2) + "\n")
  console.log(`[sync-mcp] Updated ${claudeJsonPath}`)
} else {
  console.warn(`[sync-mcp] Skipped: ${claudeJsonPath} not found`)
}

// --- Opencode ---
// ベース設定(リポジトリ管理)を読み込み、MCP をマージした生成物をリポジトリ内に出力する。
// ~/.config/opencode/opencode.jsonc は home-manager がこの生成物へ symlink するため、
// ベースファイルを直接書き換えない。
const opencodeBasePath = resolve(DOTFILES, "home-manager/programs/opencode/opencode.jsonc")
const opencodeOutPath = resolve(DOTFILES, "home-manager/programs/opencode/.opencode.jsonc")

type McpServer = {
  command?: string
  args?: string[]
  env?: Record<string, string>
  type?: string
  url?: string
}

type OpencodeMcpServerLocal = {
  type: "local"
  command: string[]
  environment?: Record<string, string>
}

type OpencodeMcpServerRemote = {
  type: "remote"
  url: string
}

type OpencodeMcpServer = OpencodeMcpServerLocal | OpencodeMcpServerRemote

function toOpencodeFormat(servers: Record<string, McpServer>) {
  const result: Record<string, OpencodeMcpServer> = {}
  for (const [name, server] of Object.entries(servers)) {
    if (server.url) {
      result[name] = { type: "remote", url: server.url }
    } else if (server.command) {
      const cmd = [server.command, ...(server.args ?? [])]
      const entry: OpencodeMcpServerLocal = {
        type: "local",
        command: cmd,
      }
      if (server.env && Object.keys(server.env).length > 0) {
        entry.environment = server.env
      }
      result[name] = entry
    }
  }
  return result
}

if (existsSync(opencodeBasePath)) {
  const baseText = readFileSync(opencodeBasePath, "utf-8")
  const opencodeMcp = toOpencodeFormat(mcpCode.mcpServers ?? {})
  // コメントを残すため、mcp.servers だけを書き換える
  const edits = modifyJsonc(baseText, ["mcp", "servers"], opencodeMcp, {
    formattingOptions: { insertSpaces: true, tabSize: 2 },
  })
  const outDir = dirname(opencodeOutPath)
  if (!existsSync(outDir)) mkdirSync(outDir, { recursive: true })
  writeFileSync(opencodeOutPath, applyEdits(baseText, edits))
  console.log(`[sync-mcp] Updated ${opencodeOutPath}`)
}

// --- Codex ---
// ベース設定 + ローカル上書き + MCP をマージして TOML で出力
const codexBasePath = resolve(DOTFILES, "home-manager/programs/codex/config.base.toml")
const codexLocalPath = resolve(DOTFILES, "home-manager/programs/codex/config.local.toml")
const codexOutPath = `${HOME}/.codex/config.toml`
// Codex provides Figma through its plugin, so avoid a duplicate MCP connection and OAuth warning.
const codexExcludedMcpServers = new Set(["figma-remote"])

function toTomlKey(key: string): string {
  if (/^[a-zA-Z0-9_-]+$/.test(key)) return key
  return `"${key.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`
}

function toToml(obj: Record<string, unknown>, prefix = ""): string {
  const lines: string[] = []
  const simple: [string, unknown][] = []
  const tables: [string, unknown][] = []

  for (const [key, value] of Object.entries(obj)) {
    if (typeof value === "object" && value !== null && !Array.isArray(value)) {
      tables.push([key, value])
    } else {
      simple.push([key, value])
    }
  }

  for (const [key, value] of simple) {
    lines.push(`${toTomlKey(key)} = ${toTomlValue(value)}`)
  }

  for (const [key, value] of tables) {
    const quotedKey = toTomlKey(key)
    const fullKey = prefix ? `${prefix}.${quotedKey}` : quotedKey
    lines.push("")
    lines.push(`[${fullKey}]`)
    const nested = value as Record<string, unknown>
    const nestedSimple: [string, unknown][] = []
    const nestedTables: [string, unknown][] = []
    for (const [nk, nv] of Object.entries(nested)) {
      if (typeof nv === "object" && nv !== null && !Array.isArray(nv)) {
        nestedTables.push([nk, nv])
      } else {
        nestedSimple.push([nk, nv])
      }
    }
    for (const [nk, nv] of nestedSimple) {
      lines.push(`${toTomlKey(nk)} = ${toTomlValue(nv)}`)
    }
    for (const [nk, nv] of nestedTables) {
      lines.push(toToml({ [nk]: nv }, fullKey))
    }
  }

  return lines.join("\n")
}

function toTomlValue(value: unknown): string {
  if (typeof value === "string") {
    return `"${value.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`
  }
  if (typeof value === "number" || typeof value === "boolean") {
    return String(value)
  }
  if (Array.isArray(value)) return `[${value.map(toTomlValue).join(", ")}]`
  return String(value)
}

function splitTomlSectionKey(section: string): string[] {
  const parts: string[] = []
  let i = 0
  while (i < section.length) {
    if (section[i] === '"') {
      const end = section.indexOf('"', i + 1)
      if (end === -1) {
        parts.push(section.slice(i + 1))
        break
      }
      parts.push(section.slice(i + 1, end))
      i = end + 1
      if (i < section.length && section[i] === ".") i++
    } else {
      const dot = section.indexOf(".", i)
      const quote = section.indexOf('"', i)
      let end: number
      if (dot === -1) end = section.length
      else if (quote !== -1 && quote < dot) end = quote
      else end = dot
      const part = section.slice(i, end).trim()
      if (part) parts.push(part)
      i = end
      if (i < section.length && section[i] === ".") i++
    }
  }
  return parts
}

function parseSimpleToml(text: string): Record<string, unknown> {
  const result: Record<string, unknown> = {}
  let currentSection: string | null = null
  const lines = text.split("\n")

  for (let i = 0; i < lines.length; i++) {
    const trimmed = lines[i].trim()
    if (!trimmed || trimmed.startsWith("#")) continue

    const sectionMatch = trimmed.match(/^\[(.+)\]$/)
    if (sectionMatch) {
      currentSection = sectionMatch[1]
      continue
    }

    const kvMatch = trimmed.match(/^([^=]+?)\s*=\s*(.+)$/)
    if (kvMatch) {
      const key = kvMatch[1].trim().startsWith('"')
        ? (parseTomlValue(kvMatch[1].trim()) as string)
        : kvMatch[1].trim()
      let rawValue = kvMatch[2].trim()

      // 複数行配列の結合: [ で始まるが ] で終わらない場合、後続行を結合
      if (rawValue.startsWith("[") && !rawValue.endsWith("]")) {
        while (i + 1 < lines.length) {
          i++
          const nextLine = lines[i].trim()
          rawValue += " " + nextLine
          if (nextLine.endsWith("]")) break
        }
      }

      const value = parseTomlValue(rawValue)

      if (currentSection) {
        const parts = splitTomlSectionKey(currentSection)
        let obj = result as Record<string, unknown>
        for (const part of parts) {
          if (!(part in obj)) obj[part] = {}
          obj = obj[part] as Record<string, unknown>
        }
        obj[key] = value
      } else {
        result[key] = value
      }
    }
  }
  return result
}

function parseTomlValue(raw: string): unknown {
  if (raw === "true") return true
  if (raw === "false") return false
  if (/^-?\d+$/.test(raw)) return parseInt(raw, 10)
  if (/^-?\d+\.\d+$/.test(raw)) return parseFloat(raw)
  if (raw.startsWith('"') && raw.endsWith('"')) {
    return raw.slice(1, -1).replace(/\\"/g, '"').replace(/\\\\/g, "\\")
  }
  if (raw.startsWith("[") && raw.endsWith("]")) {
    const inner = raw.slice(1, -1).trim()
    if (!inner) return []
    return inner
      .split(",")
      .map((s) => s.trim())
      .filter((s) => s !== "")
      .map((s) => parseTomlValue(s))
  }
  return raw
}

type CodexMcpServerStdio = {
  command: string
  args?: string[]
  env?: Record<string, string>
}

type CodexMcpServerRemote = {
  url: string
}

type CodexMcpServer = CodexMcpServerStdio | CodexMcpServerRemote

function toCodexFormat(
  servers: Record<string, McpServer>,
  excludedServers: ReadonlySet<string> = new Set(),
) {
  const result: Record<string, CodexMcpServer> = {}
  for (const [name, server] of Object.entries(servers)) {
    if (excludedServers.has(name)) continue

    if (server.url) {
      result[name] = { url: server.url }
    } else if (server.command) {
      const entry: CodexMcpServerStdio = {
        command: server.command,
      }
      if (server.args && server.args.length > 0) {
        entry.args = server.args
      }
      if (server.env && Object.keys(server.env).length > 0) {
        entry.env = server.env
      }
      result[name] = entry
    }
  }
  return result
}

function deepMerge(
  target: Record<string, unknown>,
  source: Record<string, unknown>,
): Record<string, unknown> {
  for (const [key, value] of Object.entries(source)) {
    const existing = target[key]
    if (
      typeof value === "object" &&
      value !== null &&
      !Array.isArray(value) &&
      typeof existing === "object" &&
      existing !== null &&
      !Array.isArray(existing)
    ) {
      target[key] = deepMerge(existing as Record<string, unknown>, value as Record<string, unknown>)
    } else {
      target[key] = value
    }
  }
  return target
}

if (existsSync(codexBasePath)) {
  const baseText = readFileSync(codexBasePath, "utf-8")
  const merged = parseSimpleToml(baseText)
  // Layer in local-only overrides (gitignored).
  if (existsSync(codexLocalPath)) {
    const localText = readFileSync(codexLocalPath, "utf-8")
    deepMerge(merged, parseSimpleToml(localText))
  }
  // Preserve Codex-managed state when regenerating config.
  if (existsSync(codexOutPath)) {
    const existing = parseSimpleToml(readFileSync(codexOutPath, "utf-8"))
    for (const key of ["projects", "notice", "tui"]) {
      if (existing[key] !== undefined) {
        merged[key] = deepMerge(
          existing[key] as Record<string, unknown>,
          (merged[key] as Record<string, unknown> | undefined) ?? {},
        )
      }
    }
    const hooks = existing.hooks as Record<string, unknown> | undefined
    if (hooks?.state !== undefined) {
      merged.hooks = {
        ...(merged.hooks as Record<string, unknown> | undefined),
        state: hooks.state,
      }
    }
  }
  // Remove existing mcp_servers
  delete merged.mcp_servers
  // Add new mcp_servers
  const codexMcp = toCodexFormat(mcpCode.mcpServers ?? {}, codexExcludedMcpServers)
  merged.mcp_servers = codexMcp
  const outDir = dirname(codexOutPath)
  if (!existsSync(outDir)) mkdirSync(outDir, { recursive: true })
  const tomlContent = toToml(merged) + "\n"
  writeFileSync(codexOutPath, tomlContent)
  console.log(`[sync-mcp] Updated ${codexOutPath}`)
}

// --- Pi ---
// Pi v1.9+ のビルトイン MCP (~/.pi/agent/mcp.json) へ mcpServers を同期
const piMcpOutPath = `${HOME}/.pi/agent/mcp.json`
{
  const piMcp = {
    $schema: "https://pi.dev/schemas/mcp.schema.json",
    mcpServers: mcpCode.mcpServers ?? {},
  }
  const outDir = dirname(piMcpOutPath)
  if (!existsSync(outDir)) mkdirSync(outDir, { recursive: true })
  writeFileSync(piMcpOutPath, JSON.stringify(piMcp, null, 2) + "\n")
  console.log(`[sync-mcp] Updated ${piMcpOutPath}`)
}
