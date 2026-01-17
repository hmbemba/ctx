## cache.nim - Cache directory management

import std / [
    os
    ,strutils
    ,algorithm
    ,times
]
import config

proc getExeDir*(): string =
    ## Get directory where the executable lives
    result = getAppDir()

proc getCacheDir*(): string =
    ## Get the full path to the cache directory
    result = getExeDir() / CacheDirName

proc ensureCacheDir*() =
    ## Create cache directory if it doesn't exist
    let dir = getCacheDir()
    if not dirExists(dir):
        createDir(dir)

proc toSafePath*(query: string): string =
    ## Convert a query string to a filesystem-safe directory name
    result = query
        .replace("://", "_")
        .replace("/"  , "_")
        .replace("\\" , "_")
        .replace(":"  , "_")
        .replace("?"  , "_")
        .replace("&"  , "_")
        .replace("="  , "_")
        .replace("#"  , "_")
        .replace(" "  , "_")
        .replace("."  , "_")
    
    ## Remove leading/trailing underscores and collapse multiples
    while "__" in result:
        result = result.replace("__", "_")
    result = result.strip(chars = {'_'})
    
    ## Truncate if too long (max 200 chars for safety)
    if result.len > 200:
        result = result[0 ..< 200]

proc getCachedPath*(query: string): string =
    ## Get the cache directory path for a given query
    result = getCacheDir() / toSafePath(query)

proc isCached*(query: string): bool =
    ## Check if a query result is already cached
    result = dirExists(getCachedPath(query))

proc getCachedContent*(query: string): string =
    ## Read the cached markdown content for a query
    let cachePath   = getCachedPath(query)
    let contentFile = cachePath / "content.md"
    
    if fileExists(contentFile):
        result = readFile(contentFile)
    else:
        result = ""

proc saveToCache*(query: string, content: string) =
    ## Save content to the cache directory
    ensureCacheDir()
    
    let cachePath   = getCachedPath(query)
    let contentFile = cachePath / "content.md"
    let metaFile    = cachePath / "meta.txt"
    
    if not dirExists(cachePath):
        createDir(cachePath)
    
    writeFile(contentFile, content)
    
    ## Save metadata
    let meta = "query: " & query & "\n" &
               "cached: " & $now() & "\n"
    writeFile(metaFile, meta)

type
    CacheEntry * = object
        name       * : string
        query      * : string
        cachedAt   * : string
        sizeMB     * : float

proc listCachedContexts*(): seq[CacheEntry] =
    ## List all cached contexts
    let cacheDir = getCacheDir()
    
    if not dirExists(cacheDir):
        return @[]
    
    for kind, path in walkDir(cacheDir):
        if kind == pcDir:
            var entry = CacheEntry(name: path.lastPathPart)
            
            let metaFile    = path / "meta.txt"
            let contentFile = path / "content.md"
            
            if fileExists(metaFile):
                let lines = readFile(metaFile).splitLines()
                for line in lines:
                    if line.startsWith("query: "):
                        entry.query = line[7 .. ^1]
                    elif line.startsWith("cached: "):
                        entry.cachedAt = line[8 .. ^1]
            
            if fileExists(contentFile):
                let size     = getFileSize(contentFile)
                entry.sizeMB = size.float / (1024 * 1024)
            
            result.add(entry)
    
    ## Sort by cached date, most recent first
    result.sort do (a, b: CacheEntry) -> int:
        cmp(b.cachedAt, a.cachedAt)

proc removeFromCache*(query: string): bool =
    ## Remove a cached context
    let cachePath = getCachedPath(query)
    if dirExists(cachePath):
        removeDir(cachePath)
        result = true
    else:
        result = false
