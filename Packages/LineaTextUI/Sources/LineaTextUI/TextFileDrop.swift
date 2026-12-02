import AppKit
import UniformTypeIdentifiers

/// 拖入文件时共用的纯文本筛选。
///
/// 编辑区的 `LineaTextView` 与窗口层的拖放容器都通过这里判断，
/// 避免一处能拖、另一处不能拖，或把二进制文件交给严格 UTF-8 读取层。
public enum TextFileDrop {
    /// 常见文本/源码扩展名。
    ///
    /// UTI 数据库会随系统版本和已安装 App 变化：例如 `.ts` 可能被识别成
    /// MPEG 视频、`.conf` 可能被其他 App 抢占。这里先按扩展名放行，
    /// 不依赖运行环境的类型注册，保证代码/配置文件稳定可拖入。
    private static let commonTextExtensions: Set<String> = [
        // 纯文本与文档
        "txt", "text", "log", "md", "markdown", "rst", "org", "adoc", "asciidoc",
        "tex", "csv", "tsv", "diff", "patch", "srt", "vtt",
        // 配置
        "json", "jsonc", "xml", "yaml", "yml", "toml", "ini", "cfg", "conf",
        "properties", "env", "editorconfig",
        // 脚本
        "sh", "bash", "zsh", "fish", "py", "rb", "php", "pl", "lua", "tcl",
        "ps1", "bat", "cmd",
        // 前端
        "js", "mjs", "cjs", "jsx", "ts", "tsx", "css", "scss", "sass", "less",
        "html", "htm", "vue", "svelte",
        // 通用编程语言
        "c", "h", "cc", "cpp", "cxx", "hpp", "hxx", "m", "mm", "cs",
        "java", "kt", "kts", "go", "rs", "swift", "scala", "clj", "ex", "exs",
        "erl", "hrl", "hs", "lhs", "ml", "mli", "fs", "fsx", "dart",
        // 查询与数据描述
        "sql", "graphql", "gql", "proto", "thrift", "avsc",
        // 构建文件
        "cmake", "mk", "gradle", "bazel", "bzl",
    ]

    /// 从拖拽粘贴板读出可作为纯文本打开的常规文件。
    public static func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        guard pasteboard.types?.contains(.fileURL) == true else { return [] }

        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
        ]
        let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: options
        ) ?? []

        return objects
            .compactMap { ($0 as? NSURL) as URL? }
            .filter(isTextFile)
    }

    /// 判断是否为可作为纯文本打开的文件。
    ///
    /// 判定顺序：
    /// 1. 无扩展名或命中常见文本扩展名 —— 放行；
    /// 2. 系统动态生成的未知类型 —— 放行，由读取层按严格 UTF-8 决定；
    /// 3. 声明为文本的类型 —— 放行；
    /// 4. 其余已知类型（图片、压缩包、应用程序等）—— 拒绝。
    public static func isTextFile(_ url: URL) -> Bool {
        guard url.isFileURL, !url.hasDirectoryPath else { return false }

        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty else { return true }
        if commonTextExtensions.contains(ext) { return true }

        guard let type = UTType(filenameExtension: ext) else { return true }
        // 系统动态生成的未知类型无法判断内容，交给读取层按 UTF-8 决定。
        if type.identifier.hasPrefix("dyn.") { return true }
        return type.conforms(to: .text)
    }
}
