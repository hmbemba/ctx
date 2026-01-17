## sources/web.nim - Web documentation fetching via Jina Reader API

import std / [
    httpclient
    ,strutils
    ,uri
    ,os
]
import ../config

const
    JinaReaderBase * = "https://r.jina.ai/"

proc fetchWebContent*(url: string): seq[FileEntry] =
    ## Fetch web content using Jina Reader API
    ## The Jina Reader converts web pages to clean markdown
    result = @[]
    
    ## Validate URL
    if not (url.startsWith("http://") or url.startsWith("https://")):
        echo "Error: Invalid URL: ", url
        return @[]
    
    ## Skip GitHub URLs - those should use the GitHub handler
    if "github.com" in url:
        echo "Error: Use the GitHub handler for GitHub URLs"
        return @[]
    
    echo "Fetching via Jina Reader: ", url
    
    let jinaUrl = JinaReaderBase & url
    
    var client = newHttpClient()
    client.headers = newHttpHeaders({
        "Accept"     : "text/markdown"
        ,"User-Agent" : "ctx-cli/0.1"
    })
    
    ## Check for Jina API key (optional, increases rate limits)
    let apiKey = getEnv("CTX_JINA_TOKEN", getEnv("JINA_API_KEY", ""))
    if apiKey.len > 0:
        client.headers["Authorization"] = "Bearer " & apiKey
        echo "  Using Jina API key"
    
    try:
        let content = client.getContent(jinaUrl)
        
        if content.len > 0:
            result.add(FileEntry(
                path    : url
                ,content : content
            ))
            echo "  Fetched ", content.len, " characters"
        else:
            echo "  Warning: Empty response from Jina Reader"
    
    except HttpRequestError as e:
        echo "Error fetching URL: ", e.msg
        if "429" in e.msg:
            echo "  Hint: Rate limited. Set CTX_JINA_TOKEN for higher limits"
    except:
        echo "Error fetching URL: ", getCurrentExceptionMsg()
    finally:
        client.close()

proc fetchMultipleUrls*(urls: seq[string]): seq[FileEntry] =
    ## Fetch multiple URLs
    result = @[]
    
    for url in urls:
        let entries = fetchWebContent(url)
        result.add(entries)

proc isWebUrl*(query: string): bool =
    ## Check if a query is a web URL (but not GitHub)
    if not (query.startsWith("http://") or query.startsWith("https://")):
        return false
    
    if "github.com" in query:
        return false
    
    result = true
