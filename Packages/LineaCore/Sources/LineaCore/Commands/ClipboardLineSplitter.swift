import Foundation

/// 剪贴板文本按行分割，用于多光标按行分发粘贴。
///
/// 规则：
/// - 以 UTF-16 扫描，兼容 `\r\n`（算一个终止符）、`\r`、`\n`；
///   不能用 Swift `Character` 遍历，否则 CRLF 会被当成一个字符而漏判。
/// - 分割结果不含行终止符。
/// - 原文以换行结尾时，仅移除由该换行产生的末尾空项；
///   中间空行和有意保留的末尾空行不受影响。
/// - U+2028/U+2029 不视为换行，原样保留在行内容中。
/// - 该分割只用于行数判断和按行分发，各行的文本内容保持原样。
public enum ClipboardLineSplitter {
    public static func split(_ text: String) -> [String] {
        let units = Array(text.utf16)
        var lines: [String] = []
        var lineStart = 0
        var index = 0

        while index < units.count {
            switch units[index] {
            case 0x0A: // LF
                lines.append(string(from: units, range: lineStart..<index))
                index += 1
                lineStart = index

            case 0x0D: // CR；紧跟 LF 时按 CRLF 整体处理
                lines.append(string(from: units, range: lineStart..<index))
                index += (index + 1 < units.count && units[index + 1] == 0x0A) ? 2 : 1
                lineStart = index

            default:
                index += 1
            }
        }

        // 没有以换行结尾时补上最后一行；以换行结尾则不追加空项。
        if lineStart < units.count {
            lines.append(string(from: units, range: lineStart..<units.count))
        }
        return lines
    }

    private static func string(
        from units: [UInt16],
        range: Range<Int>
    ) -> String {
        String(decoding: units[range], as: UTF16.self)
    }
}
