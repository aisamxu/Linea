import Foundation
import Testing
@testable import LineaCore

@Suite("ClipboardLineSplitter")
struct ClipboardLineSplitterTests {
    @Test func splitsLF() {
        #expect(ClipboardLineSplitter.split("a\nb\nc") == ["a", "b", "c"])
    }

    @Test func splitsCR() {
        #expect(ClipboardLineSplitter.split("a\rb\rc") == ["a", "b", "c"])
    }

    @Test func splitsCRLFAsOneTerminator() {
        #expect(ClipboardLineSplitter.split("a\r\nb\r\nc") == ["a", "b", "c"])
    }

    @Test func dropsOnlyTrailingEmptyItemProducedByFinalNewline() {
        // 末尾换行只移除它自己产生的空项，倒数第二个空行是有意保留的空行。
        #expect(ClipboardLineSplitter.split("a\n\n") == ["a", ""])
        #expect(ClipboardLineSplitter.split("a\r\nb\r\n") == ["a", "b"])
        #expect(ClipboardLineSplitter.split("a\r") == ["a"])
    }

    @Test func keepsInteriorAndIntentionalTrailingEmptyLines() {
        #expect(ClipboardLineSplitter.split("a\n\nb") == ["a", "", "b"])
        #expect(ClipboardLineSplitter.split("a\r\n\r\nb") == ["a", "", "b"])
        // 两个末尾换行：第一个产生中间空行，第二个产生被移除的末尾空项。
        #expect(ClipboardLineSplitter.split("a\n\n\n") == ["a", "", ""])
    }

    @Test func handlesEmptyAndAllNewlineText() {
        #expect(ClipboardLineSplitter.split("") == [])
        #expect(ClipboardLineSplitter.split("\n") == [""])
        #expect(ClipboardLineSplitter.split("\r\n") == [""])
        #expect(ClipboardLineSplitter.split("\n\n") == ["", ""])
    }

    @Test func mixedTerminators() {
        #expect(
            ClipboardLineSplitter.split("a\nb\r\nc\rd")
                == ["a", "b", "c", "d"]
        )
    }

    @Test func doesNotSplitUnicodeLineSeparators() {
        // U+2028/U+2029 不在按行粘贴的换行口径内，原样保留在行内容中。
        #expect(
            ClipboardLineSplitter.split("a\u{2028}b\u{2029}c")
                == ["a\u{2028}b\u{2029}c"]
        )
    }

    @Test func preservesContentIncludingEmojiAndCJK() {
        #expect(
            ClipboardLineSplitter.split("你好😀\n世界")
                == ["你好😀", "世界"]
        )
    }
}
