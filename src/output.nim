## output.nim - Markdown formatting and output handling

import std / [
    os
    ,strutils
]
import config

proc detectLanguage*(path: string): string =
    ## Detect language from file extension for code fence
    let ext = path.splitFile.ext.toLowerAscii
    
    case ext
    of ".nim", ".nims", ".nimble":
        result = "nim"
    of ".py":
        result = "python"
    of ".js":
        result = "javascript"
    of ".ts":
        result = "typescript"
    of ".jsx":
        result = "jsx"
    of ".tsx":
        result = "tsx"
    of ".go":
        result = "go"
    of ".rs":
        result = "rust"
    of ".c", ".h":
        result = "c"
    of ".cpp", ".hpp", ".cc":
        result = "cpp"
    of ".md":
        result = "markdown"
    of ".json":
        result = "json"
    of ".yaml", ".yml":
        result = "yaml"
    of ".toml":
        result = "toml"
    of ".html", ".htm":
        result = "html"
    of ".css":
        result = "css"
    of ".sql":
        result = "sql"
    of ".sh", ".bash":
        result = "bash"
    of ".ps1":
        result = "powershell"
    of ".xml":
        result = "xml"
    of ".cfg", ".ini":
        result = "ini"
    else:
        result = ""

proc formatFileEntry*(entry: FileEntry): string =
    ## Format a single file entry as markdown
    let lang = detectLanguage(entry.path)
    
    result = "## " & entry.path & "\n\n"
    result &= "```" & lang & "\n"
    result &= entry.content
    
    ## Ensure content ends with newline
    if not result.endsWith("\n"):
        result &= "\n"
    
    result &= "```\n\n"

proc formatAllEntries*(entries: seq[FileEntry], query: string): string =
    ## Format all file entries into a single markdown document
    
    ## Header
    result = "# Context: " & query & "\n\n"
    result &= "**Files:** " & $entries.len & "\n\n"
    result &= "---\n\n"
    
    ## Table of contents
    result &= "## Table of Contents\n\n"
    for i, entry in entries:
        result &= $i & ". `" & entry.path & "`\n"
    result &= "\n---\n\n"
    
    ## File contents
    for entry in entries:
        result &= formatFileEntry(entry)

proc outputToConsole*(content: string) =
    ## Output content to console
    stdout.write(content)

proc outputToFile*(content: string, path: string) =
    ## Output content to a file
    let dir = path.parentDir
    if dir.len > 0 and not dirExists(dir):
        createDir(dir)
    
    writeFile(path, content)

proc estimateTokens*(content: string): int =
    ## Rough token estimate (chars / 4)
    result = content.len div 4

proc formatSize*(bytes: int): string =
    ## Format byte size to human readable
    if bytes < 1024:
        result = $bytes & " B"
    elif bytes < 1024 * 1024:
        result = $(bytes div 1024) & " KB"
    else:
        let mb = bytes.float / (1024.0 * 1024.0)
        result = mb.formatFloat(ffDecimal, 2) & " MB"
