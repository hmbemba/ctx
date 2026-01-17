## sources/local.nim - Local file system traversal

import std / [
    os
    ,strutils
    ,algorithm
]
import ../config

proc shouldIncludeFile*(path: string): bool =
    ## Check if a file should be included based on extension
    let ext = path.splitFile.ext.toLowerAscii
    
    for allowed in TextExtensions:
        if ext == allowed:
            return true
    
    result = false

proc shouldSkipDir*(name: string): bool =
    ## Check if a directory should be skipped
    for skip in SkipNames:
        if name == skip:
            return true
    result = false

proc walkLocalRecursive(dir: string, entries: var seq[FileEntry]) =
    ## Internal recursive file collector
    for kind, path in walkDir(dir):
        let name = path.lastPathPart
        
        case kind
        of pcFile, pcLinkToFile:
            if shouldIncludeFile(path):
                let size = getFileSize(path)
                if size <= MaxFileSize:
                    try:
                        entries.add(FileEntry(
                            path    : path
                            ,content : readFile(path)
                        ))
                    except IOError:
                        echo "Warning: Could not read file: ", path
        
        of pcDir, pcLinkToDir:
            if not shouldSkipDir(name):
                walkLocalRecursive(path, entries)

proc collectLocalFiles*(rootPath: string): seq[FileEntry] =
    ## Recursively collect all text files from a local directory
    result = @[]
    
    let normalizedRoot = rootPath.normalizedPath.absolutePath
    
    if not dirExists(normalizedRoot):
        ## Check if it's a single file
        if fileExists(normalizedRoot):
            if shouldIncludeFile(normalizedRoot):
                let size = getFileSize(normalizedRoot)
                if size <= MaxFileSize:
                    result.add(FileEntry(
                        path    : normalizedRoot
                        ,content : readFile(normalizedRoot)
                    ))
            return result
        else:
            echo "Error: Path does not exist: ", normalizedRoot
            return @[]
    
    walkLocalRecursive(normalizedRoot, result)
    
    ## Sort by path for consistent output
    result.sort do (a, b: FileEntry) -> int:
        cmp(a.path, b.path)

proc walkTreeImpl(
    dir      : string
    ,prefix  : string
    ,depth   : int
    ,maxDepth: int
    ,output  : var string
) =
    ## Internal recursive tree walker
    if depth > maxDepth:
        return
    
    var entries: seq[(PathComponent, string)] = @[]
    for kind, path in walkDir(dir):
        let name = path.lastPathPart
        if kind in {pcDir, pcLinkToDir} and shouldSkipDir(name):
            continue
        entries.add((kind, path))
    
    entries.sort do (a, b: (PathComponent, string)) -> int:
        cmp(a[1].lastPathPart, b[1].lastPathPart)
    
    for i, (kind, path) in entries:
        let name      = path.lastPathPart
        let isLast    = i == entries.len - 1
        let connector = if isLast: "└── " else: "├── "
        let ext       = if kind in {pcDir, pcLinkToDir}: "/" else: ""
        
        output &= prefix & connector & name & ext & "\n"
        
        if kind in {pcDir, pcLinkToDir}:
            let newPrefix = prefix & (if isLast: "    " else: "│   ")
            walkTreeImpl(path, newPrefix, depth + 1, maxDepth, output)

proc getLocalFileTree*(rootPath: string, maxDepth: int = 3): string =
    ## Get a tree view of the directory structure
    let normalizedRoot = rootPath.normalizedPath.absolutePath
    
    if not dirExists(normalizedRoot):
        return "Error: Path does not exist: " & normalizedRoot
    
    result = normalizedRoot & "\n"
    walkTreeImpl(normalizedRoot, "", 1, maxDepth, result)
