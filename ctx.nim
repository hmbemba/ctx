## ctx.nim - Main CLI entry point

import std / [
    parseopt
    ,strutils
    ,os
    ,terminal
]
import src / [
    config
    ,cache
    ,output
]
import src / sources / [
    local
    ,github
    ,web
]

proc showHelp() =
    echo """
ctx - Context slurper for LLMs

USAGE:
    ctx                           List cached contexts (or show help if empty)
    ctx <query>                   Fetch context from URL or local path
    ctx <query> -o <file>         Output to specific file
    ctx rm <query>                Remove a cached context
    
OPTIONS:
    -o, --output <path>           Output to file instead of console
    --no-save                     Don't cache the result
    --force                       Ignore cache, refetch
    --tree                        Show file tree only (no content)
    -h, --help                    Show this help

SOURCES:
    Local path                    ctx ./my_project
    GitHub repo                   ctx https://github.com/owner/repo
    GitHub subdirectory           ctx https://github.com/owner/repo/tree/main/src
    Web documentation             ctx https://docs.stripe.com/api/refunds

ENVIRONMENT:
    CTX_GITHUB_TOKEN              GitHub API token (or GITHUB_TOKEN)
    CTX_JINA_TOKEN                Jina Reader API key (or JINA_API_KEY)

EXAMPLES:
    ctx https://github.com/SciNim/nim-plotly
    ctx https://github.com/SciNim/nim-plotly/tree/master/examples
    ctx c:/projects/myapp -o context.md
    ctx https://docs.stripe.com/api/refunds/create
    ctx --force https://github.com/owner/repo
"""

proc showCachedList() =
    let entries = listCachedContexts()
    
    if entries.len == 0:
        echo "No cached contexts found.\n"
        showHelp()
        return
    
    echo "Cached contexts:\n"
    echo "  ", "-".repeat(70)
    
    for i, entry in entries:
        let sizeStr  = entry.sizeMB.formatFloat(ffDecimal, 2) & " MB"
        let queryStr = if entry.query.len > 50: entry.query[0..47] & "..." else: entry.query
        
        echo "  ", i + 1, ". ", queryStr
        echo "     Size: ", sizeStr, "  |  Cached: ", entry.cachedAt
        echo ""
    
    echo "  ", "-".repeat(70)
    echo "\n  Use 'ctx <query>' to view a cached context"
    echo "  Use 'ctx rm <query>' to remove a cached context"

proc detectSourceKind(query: string): SourceKind =
    ## Determine what kind of source the query is
    if query.startsWith("https://github.com") or query.startsWith("http://github.com"):
        result = skGitHub
    elif query.startsWith("http://") or query.startsWith("https://"):
        result = skWeb
    else:
        result = skLocal

proc fetchContent(query: string, showTree: bool = false): seq[FileEntry] =
    ## Fetch content based on query type
    let kind = detectSourceKind(query)
    
    if showTree:
        case kind
        of skLocal:
            echo getLocalFileTree(query)
        of skGitHub:
            echo getGitHubRepoTree(query)
        of skWeb:
            echo "Tree view not available for web URLs"
        return @[]
    
    case kind
    of skLocal:
        result = collectLocalFiles(query)
    of skGitHub:
        result = collectGitHubFiles(query)
    of skWeb:
        result = fetchWebContent(query)

proc parseArgs(): CtxOptions =
    ## Parse command line arguments
    result = CtxOptions()
    
    var p = initOptParser()
    var positionalArgs: seq[string] = @[]
    var showTree = false
    var expectOutput = false
    
    while true:
        p.next()
        case p.kind
        of cmdEnd:
            break
        
        of cmdShortOption, cmdLongOption:
            case p.key.toLowerAscii
            of "h", "help":
                result.showHelp = true
            of "o", "output":
                if p.val.len > 0:
                    result.outputPath = p.val
                else:
                    expectOutput = true  ## Next argument is the output path
            of "no-save":
                result.noSave = true
            of "force":
                result.force = true
            of "tree":
                showTree = true
            else:
                echo "Unknown option: ", p.key
                result.showHelp = true
        
        of cmdArgument:
            if expectOutput:
                result.outputPath = p.key
                expectOutput = false
            else:
                positionalArgs.add(p.key)
    
    ## Handle positional arguments
    if positionalArgs.len == 0:
        result.showList = true
    elif positionalArgs.len == 1:
        result.query = positionalArgs[0]
    elif positionalArgs.len == 2 and positionalArgs[0] == "rm":
        ## ctx rm <query>
        result.query = positionalArgs[1]
        result.noSave = true  ## Signal to remove
    else:
        result.query = positionalArgs[0]
    
    ## Store tree flag in a hacky way (we'll refactor later)
    if showTree:
        result.outputPath = "__TREE__"

proc run() =
    let opts = parseArgs()
    
    if opts.showHelp:
        showHelp()
        return
    
    if opts.showList:
        showCachedList()
        return
    
    ## Handle remove command
    if opts.noSave and opts.query.len > 0 and commandLineParams().len >= 2 and commandLineParams()[0] == "rm":
        if removeFromCache(opts.query):
            echo "Removed cached context: ", opts.query
        else:
            echo "Context not found in cache: ", opts.query
        return
    
    ## Handle tree view
    if opts.outputPath == "__TREE__":
        discard fetchContent(opts.query, showTree = true)
        return
    
    ## Check cache first (unless --force)
    if not opts.force and isCached(opts.query):
        echo "Using cached context for: ", opts.query
        let content = getCachedContent(opts.query)
        
        if opts.outputPath.len > 0:
            outputToFile(content, opts.outputPath)
            echo "Saved to: ", opts.outputPath
        else:
            outputToConsole(content)
        
        return
    
    ## Fetch fresh content
    let entries = fetchContent(opts.query)
    
    if entries.len == 0:
        echo "No files found for: ", opts.query
        return
    
    ## Format output
    let content = formatAllEntries(entries, opts.query)
    
    echo ""
    echo "Formatted ", entries.len, " files"
    echo "Total size: ", formatSize(content.len)
    echo "Est. tokens: ~", estimateTokens(content)
    echo ""
    
    ## Save to cache (unless --no-save)
    if not opts.noSave:
        saveToCache(opts.query, content)
        echo "Cached to: ", getCachedPath(opts.query)
    
    ## Output
    if opts.outputPath.len > 0:
        outputToFile(content, opts.outputPath)
        echo "Saved to: ", opts.outputPath
    else:
        outputToConsole(content)

when isMainModule:
    run()
