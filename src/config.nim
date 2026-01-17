## config.nim - Constants and shared types for ctx

const
    AppName       * = "ctx"
    AppVersion    * = "0.1.0"
    CacheDirName  * = "ctx_cache"

    TextExtensions * = [
        ".nim"
        ,".nims"
        ,".nimble"
        ,".cfg"
        ,".py"
        ,".js"
        ,".ts"
        ,".jsx"
        ,".tsx"
        ,".go"
        ,".rs"
        ,".c"
        ,".h"
        ,".cpp"
        ,".hpp"
        ,".md"
        ,".txt"
        ,".json"
        ,".yaml"
        ,".yml"
        ,".toml"
        ,".ini"
        ,".html"
        ,".css"
        ,".sql"
        ,".sh"
        ,".bat"
        ,".ps1"
        ,".xml"
        ,".csv"
    ]

    ## Files/dirs to always skip
    SkipNames * = [
        ".git"
        ,".svn"
        ,".hg"
        ,"node_modules"
        ,"__pycache__"
        ,".venv"
        ,"venv"
        ,".env"
        ,"dist"
        ,"build"
        ,".idea"
        ,".vscode"
    ]

    ## Max file size to include (bytes) - 500KB default
    MaxFileSize * = 500 * 1024

type
    SourceKind * = enum
        skLocal
        skGitHub
        skWeb

    CtxOptions * = object
        query      * : string
        outputPath * : string      ## -o flag, empty = console
        noSave     * : bool        ## --no-save
        force      * : bool        ## --force
        showHelp   * : bool        ## -h, --help
        showList   * : bool        ## no args provided

    FileEntry * = object
        path    * : string         ## Full path or URL
        content * : string         ## File contents
