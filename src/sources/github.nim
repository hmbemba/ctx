## sources/github.nim - GitHub API interactions

import std / [
    httpclient
    ,json
    ,strutils
    ,uri
    ,os
    ,algorithm
]
import ../config

type
    GitHubFile = object
        name        : string
        path        : string
        downloadUrl : string
        fileType    : string  ## "file" or "dir"
        size        : int

proc parseGitHubUrl*(url: string): tuple[owner: string, repo: string, path: string, branch: string] =
    ## Parse a GitHub URL into components
    ## Handles:
    ##   https://github.com/owner/repo
    ##   https://github.com/owner/repo/tree/branch/path
    ##   https://github.com/owner/repo/blob/branch/path
    
    var cleanUrl = url
    if cleanUrl.endsWith("/"):
        cleanUrl = cleanUrl[0 ..< ^1]
    
    ## Remove protocol
    cleanUrl = cleanUrl.replace("https://github.com/", "")
    cleanUrl = cleanUrl.replace("http://github.com/", "")
    
    let parts = cleanUrl.split("/")
    
    if parts.len < 2:
        return ("", "", "", "")
    
    result.owner  = parts[0]
    result.repo   = parts[1]
    result.branch = "master"  ## Default, will try to detect
    result.path   = ""
    
    if parts.len > 2:
        ## Check for tree/blob indicator
        if parts[2] in ["tree", "blob"] and parts.len > 3:
            result.branch = parts[3]
            if parts.len > 4:
                result.path = parts[4 .. ^1].join("/")
        else:
            ## Assume it's a path under default branch
            result.path = parts[2 .. ^1].join("/")

proc getContentsUrl(owner, repo, path: string): string =
    ## Build GitHub API contents URL
    result = "https://api.github.com/repos/" & owner & "/" & repo & "/contents"
    if path.len > 0:
        result &= "/" & path

proc fetchGitHubContents(client: HttpClient, url: string): JsonNode =
    ## Fetch contents from GitHub API
    let response = client.getContent(url)
    result       = parseJson(response)

proc shouldIncludeGitHubFile(path: string, size: int): bool =
    ## Check if a GitHub file should be included
    let ext = path.splitFile.ext.toLowerAscii
    
    ## Check extension
    var extAllowed = false
    for allowed in TextExtensions:
        if ext == allowed:
            extAllowed = true
            break
    
    if not extAllowed:
        return false
    
    ## Check size
    if size > MaxFileSize:
        return false
    
    result = true

proc collectGitHubFilesRecursive(
    client   : HttpClient
    ,owner   : string
    ,repo    : string
    ,path    : string
    ,entries : var seq[FileEntry]
    ,baseUrl : string
) =
    ## Recursively collect files from GitHub
    let url      = getContentsUrl(owner, repo, path)
    let contents = fetchGitHubContents(client, url)
    
    if contents.kind == JArray:
        for item in contents:
            let itemType    = item["type"].getStr
            let itemPath    = item["path"].getStr
            let itemName    = item["name"].getStr
            
            if itemType == "file":
                let size = item["size"].getInt
                if shouldIncludeGitHubFile(itemPath, size):
                    let downloadUrl = item["download_url"].getStr
                    if downloadUrl.len > 0:
                        try:
                            echo "  Fetching: ", itemPath
                            let content  = client.getContent(downloadUrl)
                            let fullPath = baseUrl & "/" & itemPath
                            entries.add(FileEntry(
                                path    : fullPath
                                ,content : content
                            ))
                        except:
                            echo "  Warning: Could not fetch: ", itemPath
            
            elif itemType == "dir":
                ## Check if should skip
                var skip = false
                for skipName in SkipNames:
                    if itemName == skipName:
                        skip = true
                        break
                
                if not skip:
                    collectGitHubFilesRecursive(client, owner, repo, itemPath, entries, baseUrl)

proc collectGitHubFiles*(url: string): seq[FileEntry] =
    ## Collect all files from a GitHub repository or subdirectory
    result = @[]
    
    let (owner, repo, path, branch) = parseGitHubUrl(url)
    discard branch  ## Not used yet, but will be for branch support
    
    if owner.len == 0 or repo.len == 0:
        echo "Error: Invalid GitHub URL: ", url
        return @[]
    
    echo "Fetching from GitHub: ", owner, "/", repo
    if path.len > 0:
        echo "  Path: ", path
    
    var client = newHttpClient()
    client.headers = newHttpHeaders({
        "Accept"     : "application/vnd.github.v3+json"
        ,"User-Agent" : "ctx-cli/0.1"
    })
    
    ## Check for GitHub token in environment
    let token = getEnv("CTX_GITHUB_TOKEN", getEnv("GITHUB_TOKEN", ""))
    if token.len > 0:
        client.headers["Authorization"] = "token " & token
        echo "  Using GitHub token for authentication"
    
    let baseUrl = "https://github.com/" & owner & "/" & repo
    
    try:
        collectGitHubFilesRecursive(client, owner, repo, path, result, baseUrl)
    except HttpRequestError as e:
        echo "Error fetching from GitHub: ", e.msg
        if "rate limit" in e.msg.toLowerAscii or "403" in e.msg:
            echo "  Hint: Set CTX_GITHUB_TOKEN or GITHUB_TOKEN environment variable"
    except JsonParsingError as e:
        echo "Error parsing GitHub response: ", e.msg
    finally:
        client.close()
    
    ## Sort by path
    result.sort do (a, b: FileEntry) -> int:
        cmp(a.path, b.path)
    
    echo "  Collected ", result.len, " files"

proc walkGitHubTreeImpl(
    client      : HttpClient
    ,owner      : string
    ,repo       : string
    ,currentPath: string
    ,prefix     : string
    ,depth      : int
    ,output     : var string
) =
    ## Internal recursive GitHub tree walker
    if depth > 3:
        return
    
    let url      = getContentsUrl(owner, repo, currentPath)
    let contents = fetchGitHubContents(client, url)
    
    if contents.kind != JArray:
        return
    
    var items: seq[(string, string, string)] = @[]  ## (type, name, path)
    for item in contents:
        let itemType = item["type"].getStr
        let itemName = item["name"].getStr
        let itemPath = item["path"].getStr
        
        ## Skip hidden and ignored
        if itemName.startsWith("."):
            continue
        var skip = false
        for skipName in SkipNames:
            if itemName == skipName:
                skip = true
                break
        if skip:
            continue
        
        items.add((itemType, itemName, itemPath))
    
    items.sort do (a, b: (string, string, string)) -> int:
        cmp(a[1], b[1])
    
    for i, (itemType, itemName, itemPath) in items:
        let isLast    = i == items.len - 1
        let connector = if isLast: "└── " else: "├── "
        let ext       = if itemType == "dir": "/" else: ""
        
        output &= prefix & connector & itemName & ext & "\n"
        
        if itemType == "dir":
            let newPrefix = prefix & (if isLast: "    " else: "│   ")
            walkGitHubTreeImpl(client, owner, repo, itemPath, newPrefix, depth + 1, output)

proc getGitHubRepoTree*(url: string): string =
    ## Get a tree view of the GitHub repository
    let (owner, repo, path, branch) = parseGitHubUrl(url)
    discard branch  ## Not used yet, but will be for branch support
    
    if owner.len == 0 or repo.len == 0:
        return "Error: Invalid GitHub URL: " & url
    
    result = url & "\n"
    
    var client = newHttpClient()
    client.headers = newHttpHeaders({
        "Accept"     : "application/vnd.github.v3+json"
        ,"User-Agent" : "ctx-cli/0.1"
    })
    
    let token = getEnv("CTX_GITHUB_TOKEN", getEnv("GITHUB_TOKEN", ""))
    if token.len > 0:
        client.headers["Authorization"] = "token " & token
    
    try:
        walkGitHubTreeImpl(client, owner, repo, path, "", 1, result)
    except:
        result &= "Error fetching tree\n"
    finally:
        client.close()
