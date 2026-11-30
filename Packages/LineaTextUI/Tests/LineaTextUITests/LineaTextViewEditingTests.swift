import AppKit
import Foundation
import LineaCore
import Testing
@testable import LineaTextUI

/// Phase 3：视图与引擎接线的编辑行为。
///
/// 串行执行，避免剪贴板等全局状态互相干扰。
@Suite("LineaTextViewEditing", .serialized)
@MainActor
struct LineaTextViewEditingTests {
    private func makeView(
        _ text: String,
        selections: [TextSelection] = [.caret(at: 0)]
    ) -> LineaTextView {
        LineaTextView(engine: EditorEngine(text: text, selections: selections))
    }

    private func point(at offset: Int, in view: LineaTextView) -> CGPoint {
        let rect = view.layoutEngine.caretRect(for: offset)
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    private func returnEvent(
        modifiers: NSEvent.ModifierFlags,
        keyCode: UInt16 = 36,
        characters: String = "\r"
    ) -> NSEvent? {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        )
    }

    // MARK: - 插入

    @Test func insertingTextReplacesCaretsAndSelections() {
        let view = makeView("abc\ndef", selections: [.caret(at: 4)])
        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.engine.text == "abc\nXdef")
        #expect(view.engine.selections == [.caret(at: 5)])

        let selected = makeView(
            "abc",
            selections: [TextSelection(range: NSRange(location: 0, length: 2))]
        )
        selected.insertText(
            "Z",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(selected.engine.text == "Zc")
        #expect(selected.engine.selections == [.caret(at: 1)])
    }

    @Test func typingUpdatesDocumentHeightAndCallback() {
        let view = makeView("one", selections: [.caret(at: 3)])
        var changes: [EditorChange] = []
        view.onChange = { changes.append($0) }

        view.insertNewline(nil)

        #expect(view.engine.text == "one\n")
        #expect(view.engine.lineCount == 2)
        #expect(view.frame.height == view.layoutEngine.lineHeight * 2)
        #expect(changes.count == 1)
        #expect(changes[0].origin == .typing)
        #expect(view.engine.isDirty)
    }

    @Test func specialInsertionsUseDocumentedCharacters() {
        let view = makeView("")

        view.insertLineBreak(nil)
        #expect(view.engine.text == "\u{2028}")

        view.insertParagraphSeparator(nil)
        #expect(view.engine.text == "\u{2028}\u{2029}")

        view.insertTab(nil)
        #expect(view.engine.text == "\u{2028}\u{2029}\t")

        view.insertBacktab(nil)
        #expect(view.engine.text == "\u{2028}\u{2029}\t\u{0019}")
    }

    @Test func multiCursorTypingIsOneUndoStep() {
        let view = makeView(
            "ab\ncd",
            selections: [.caret(at: 0), .caret(at: 3)]
        )
        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.engine.text == "Xab\nXcd")
        #expect(view.engine.selections == [.caret(at: 1), .caret(at: 5)])

        // 一次按键无论多少光标，只产生一个历史条目。
        #expect(view.engine.history.canUndo)
        #expect(view.engine.undo())
        #expect(view.engine.text == "ab\ncd")
        #expect(!view.engine.history.canUndo)
    }

    // MARK: - 删除

    @Test func deletionsCoverCharacterWordAndLine() {
        let backward = makeView("abcd", selections: [.caret(at: 2)])
        backward.deleteBackward(nil)
        #expect(backward.engine.text == "acd")
        #expect(backward.engine.selections == [.caret(at: 1)])

        let forward = makeView("abcd", selections: [.caret(at: 2)])
        forward.deleteForward(nil)
        #expect(forward.engine.text == "abd")
        #expect(forward.engine.selections == [.caret(at: 2)])

        let word = makeView("foo bar", selections: [.caret(at: 7)])
        word.deleteWordBackward(nil)
        #expect(word.engine.text == "foo ")
        #expect(word.engine.selections == [.caret(at: 4)])

        let line = makeView("abc\ndef", selections: [.caret(at: 6)])
        line.deleteToBeginningOfLine(nil)
        #expect(line.engine.text == "abc\nf")
        #expect(line.engine.selections == [.caret(at: 4)])

        let lineEnd = makeView("abc\ndef", selections: [.caret(at: 1)])
        lineEnd.deleteToEndOfLine(nil)
        #expect(lineEnd.engine.text == "a\ndef")
        #expect(lineEnd.engine.selections == [.caret(at: 1)])
    }

    @Test func deleteRemovesSelectionsAndBackspaceAtLineStartJoinsLines() {
        let selection = makeView(
            "abcdef",
            selections: [TextSelection(range: NSRange(location: 1, length: 3))]
        )
        selection.delete(nil)
        #expect(selection.engine.text == "aef")
        #expect(selection.engine.selections == [.caret(at: 1)])

        // 行首退格吃掉上一行终止符，CRLF 作为整体删除。
        let joined = makeView("ab\r\ncd", selections: [.caret(at: 4)])
        joined.deleteBackward(nil)
        #expect(joined.engine.text == "abcd")
        #expect(joined.engine.selections == [.caret(at: 2)])
    }

    // MARK: - 移动与选择

    @Test func characterWordAndLineMovements() {
        let view = makeView("abc def\nghi", selections: [.caret(at: 0)])
        view.moveRight(nil)
        #expect(view.engine.selections == [.caret(at: 1)])

        view.moveWordRight(nil)
        #expect(view.engine.selections == [.caret(at: 3)])
        view.moveWordRight(nil)
        #expect(view.engine.selections == [.caret(at: 7)])
        view.moveWordLeft(nil)
        #expect(view.engine.selections == [.caret(at: 4)])

        view.moveToEndOfLine(nil)
        #expect(view.engine.selections == [.caret(at: 7)])
        view.moveToBeginningOfLine(nil)
        #expect(view.engine.selections == [.caret(at: 0)])
        view.moveToEndOfDocument(nil)
        #expect(view.engine.selections == [.caret(at: 11)])
        view.moveToBeginningOfDocument(nil)
        #expect(view.engine.selections == [.caret(at: 0)])
    }

    @Test func movementCollapsesSelectionInsteadOfMovingFurther() {
        let view = makeView(
            "hello world",
            selections: [TextSelection(range: NSRange(location: 2, length: 4))]
        )
        view.moveLeft(nil)
        #expect(view.engine.selections == [.caret(at: 2)])

        let right = makeView(
            "hello",
            selections: [TextSelection(range: NSRange(location: 1, length: 2))]
        )
        right.moveRight(nil)
        #expect(right.engine.selections == [.caret(at: 3)])
    }

    @Test func shiftMovementExtendsFromExistingSelection() {
        let view = makeView("hello", selections: [.caret(at: 2)])
        view.moveLeftAndModifySelection(nil)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 1, length: 1))
        ])
        view.moveLeftAndModifySelection(nil)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 2))
        ])
        view.moveRightAndModifySelection(nil)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 1, length: 1))
        ])
    }

    @Test func verticalMovementKeepsOriginalColumn() {
        let view = makeView(
            "abcdef\nxy\nabcdef",
            selections: [.caret(at: 3)]
        )
        view.moveDown(nil)
        // 第二行更短，光标夹到行尾。
        #expect(view.engine.selections == [.caret(at: 9)])
        view.moveDown(nil)
        // 继续使用第一次的 x 锚点（3 列），而不是被短行压到 2 列。
        #expect(view.engine.selections == [.caret(at: 13)])

        view.moveUp(nil)
        #expect(view.engine.selections == [.caret(at: 9)])
    }

    @Test func selectAllWordAndLine() {
        let view = makeView("alpha beta\ngamma", selections: [.caret(at: 1)])

        view.selectWord(nil)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 5))
        ])

        view.selectLine(nil)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 10))
        ])

        view.selectAll(nil)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 16))
        ])

        view.moveRight(nil)
        // 有选区时方向键只折叠。
        #expect(view.engine.selections == [.caret(at: 16)])
    }

    @Test func selectLineAppliesToEveryCursor() {
        let view = makeView(
            "alpha\nbeta\ngamma",
            selections: [.caret(at: 1), .caret(at: 8)]
        )

        view.selectLine(nil)

        // 两个光标分别选中各自所在行的内容，不含行尾终止符。
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 5)),
            TextSelection(range: NSRange(location: 6, length: 4)),
        ])
    }

    @Test func selectLineMergesCursorsOnSameLine() {
        let view = makeView(
            "alpha\nbeta",
            selections: [.caret(at: 0), .caret(at: 3)]
        )

        view.selectLine(nil)

        // 同一行的多个光标产生相同范围，由 SelectionModel 去重为一个选区。
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 5))
        ])
    }

    @Test func selectLineOnEmptyLineKeepsZeroLengthSelection() {
        let view = makeView("a\n\nb", selections: [.caret(at: 2)])

        view.selectLine(nil)

        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 2, length: 0))
        ])
    }

    // MARK: - 鼠标

    @Test func clickAndDragSelectText() {
        let view = makeView("alpha\nbeta\ngamma")

        view.select(at: point(at: 2, in: view))
        #expect(view.engine.selections == [.caret(at: 2)])

        view.select(at: point(at: 2, in: view), clickCount: 2)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 5))
        ])

        view.select(at: point(at: 7, in: view), clickCount: 3)
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 6, length: 4))
        ])

        view.select(at: point(at: 1, in: view))
        view.select(
            at: point(at: 4, in: view),
            modifiers: .shift
        )
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 1, length: 3))
        ])
    }

    @Test func commandClickAddsAndRemovesCursors() {
        let view = makeView("alpha beta")
        view.select(at: point(at: 0, in: view))
        view.select(at: point(at: 3, in: view), modifiers: .command)
        #expect(view.engine.selections == [.caret(at: 0), .caret(at: 3)])

        view.select(at: point(at: 3, in: view), modifiers: .command)
        #expect(view.engine.selections == [.caret(at: 0)])

        // 最后一个光标不能被移除。
        view.select(at: point(at: 0, in: view), modifiers: .command)
        #expect(view.engine.selections == [.caret(at: 0)])
    }

    @Test func shiftControlClickAppendsCursor() {
        let view = makeView("alpha beta")
        view.select(
            at: point(at: 6, in: view),
            modifiers: [.shift, .control]
        )
        #expect(view.engine.selections == [.caret(at: 0), .caret(at: 6)])
    }

    @Test func optionClickAddsAndRemovesCursors() {
        let view = makeView("alpha beta")
        view.select(at: point(at: 0, in: view))
        view.select(at: point(at: 3, in: view), modifiers: .option)
        #expect(view.engine.selections == [.caret(at: 0), .caret(at: 3)])

        view.select(at: point(at: 3, in: view), modifiers: .option)
        #expect(view.engine.selections == [.caret(at: 0)])
    }

    @Test func shiftOptionClickAppendsCursorWithoutToggling() {
        let view = makeView("alpha beta")
        view.select(
            at: point(at: 6, in: view),
            modifiers: [.shift, .option]
        )
        #expect(view.engine.selections == [.caret(at: 0), .caret(at: 6)])

        // Shift+Option 只追加：再次点击同一位置不会移除光标。
        view.select(
            at: point(at: 6, in: view),
            modifiers: [.shift, .option]
        )
        #expect(view.engine.selections == [.caret(at: 0), .caret(at: 6)])
    }

    @Test func escapeCollapsesSelectionsToPrimary() {
        let view = makeView("alpha beta alpha")
        view.select(at: point(at: 1, in: view), clickCount: 2)
        view.selectNextOccurrence()
        #expect(view.engine.selections.count == 2)

        view.cancelOperation(nil)
        #expect(view.engine.selections.count == 1)
        #expect(view.engine.selections.last?.range.length ?? 0 > 0)
    }

    // MARK: - 剪贴板

    @Test func copyCutAndPasteUsePlainText() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        let view = makeView(
            "abcdef",
            selections: [TextSelection(range: NSRange(location: 1, length: 3))]
        )
        view.copy(nil)
        #expect(pasteboard.string(forType: .string) == "bcd")

        view.cut(nil)
        #expect(view.engine.text == "aef")
        #expect(pasteboard.string(forType: .string) == "bcd")

        view.select(at: point(at: 3, in: view))
        view.paste(nil)
        #expect(view.engine.text == "aefbcd")

        pasteboard.clearContents()
    }

    @Test func multiSelectionCopyJoinsWithNewlines() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        let view = makeView(
            "abc\ndef",
            selections: [
                TextSelection(range: NSRange(location: 2, length: 1)),
                TextSelection(range: NSRange(location: 4, length: 3)),
            ]
        )
        #expect(view.selectedText == "c\ndef")
        view.copy(nil)
        #expect(pasteboard.string(forType: .string) == "c\ndef")

        pasteboard.clearContents()
    }

    // MARK: - 多光标按行分发粘贴

    @Test func pasteDistributesLinesWhenCursorCountMatches() {
        let text = "L1\nL2\nL3\nL4\nL5"
        let view = makeView(
            text,
            selections: [
                .caret(at: 2), .caret(at: 5), .caret(at: 8), .caret(at: 11),
                .caret(at: 14),
            ]
        )

        #expect(view.pastePlainText("a\nb\nc\nd\ne"))
        #expect(view.engine.text == "L1a\nL2b\nL3c\nL4d\nL5e")
        // 剪贴板换行只用于分发，不产生新的逻辑行。
        #expect(view.engine.lineCount == 5)
        #expect(view.engine.selections == [
            .caret(at: 3), .caret(at: 7), .caret(at: 11), .caret(at: 15),
            .caret(at: 19),
        ])

        // 一次撤销完整回退文本与选区。
        view.undo(nil)
        #expect(view.engine.text == text)
        #expect(view.engine.selections == [
            .caret(at: 2), .caret(at: 5), .caret(at: 8), .caret(at: 11),
            .caret(at: 14),
        ])
    }

    @Test func pasteDistributionFollowsDocumentOrderNotCursorOrder() {
        // 光标按用户操作顺序保存，与文档顺序相反。
        let view = makeView(
            "aa\nbb",
            selections: [.caret(at: 5), .caret(at: 1)]
        )

        #expect(view.pastePlainText("B\nA"))

        #expect(view.engine.text == "aBa\nbbA")
        #expect(view.engine.selections == [.caret(at: 7), .caret(at: 2)])
        #expect(view.engine.lineCount == 2)
    }

    @Test func pasteDistributionWorksAtMiddleOfLine() {
        let view = makeView(
            "abcd",
            selections: [.caret(at: 1), .caret(at: 3)]
        )

        #expect(view.pastePlainText("X\nY"))

        // 按光标所在位置插入，而不是行尾。
        #expect(view.engine.text == "aXbcYd")
        #expect(view.engine.lineCount == 1)
    }

    @Test func pasteFallsBackWhenCountsDoNotMatch() {
        let view = makeView(
            "x\ny",
            selections: [.caret(at: 1), .caret(at: 3)]
        )

        // 2 个光标、3 行文本：保持整段文本插入到每个光标的默认行为。
        #expect(view.pastePlainText("a\nb\nc"))
        #expect(view.engine.text == "xa\nb\nc\nya\nb\nc")
    }

    @Test func pasteFallsBackForSingleCursorOrNonCaretSelection() {
        let single = makeView("a", selections: [.caret(at: 1)])
        #expect(single.pastePlainText("x\ny"))
        // 单光标即使行数相等也按整段粘贴。
        #expect(single.engine.text == "ax\ny")

        let selecting = makeView(
            "ab\ncd",
            selections: [.caret(at: 1), TextSelection(range: NSRange(location: 3, length: 1))]
        )
        #expect(selecting.pastePlainText("x\ny"))
        // 存在非空选区时按原逻辑用整段文本替换每个选区。
        #expect(selecting.engine.text == "ax\nyb\nx\nyd")
    }

    @Test func pasteAllEmptyLinesIsHandledWithoutEditing() {
        let view = makeView(
            "ab",
            selections: [.caret(at: 0), .caret(at: 2)]
        )

        // 两个换行分割出两个空行，与光标数相等：视为已按行处理，
        // 不产生编辑，也不回退为在每个光标插入换行。
        #expect(view.pastePlainText("\n\n"))
        #expect(view.engine.text == "ab")
        #expect(view.engine.lineCount == 1)
        #expect(view.engine.history.undoCount == 0)
    }

    @Test func pastePlainTextRejectsEmptyTextAndFrozenEditing() {
        let view = makeView("a", selections: [.caret(at: 1)])
        #expect(!view.pastePlainText(""))
        #expect(view.engine.text == "a")

        view.isEditable = false
        #expect(!view.pastePlainText("x"))
        #expect(view.engine.text == "a")
    }

    // MARK: - Shift+Enter 行尾换行

    @Test func shiftReturnInsertsNewlineAtLogicalLineEnd() throws {
        let view = makeView("alpha\nbeta", selections: [.caret(at: 2)])
        let event = try #require(returnEvent(modifiers: .shift))

        view.keyDown(with: event)

        // 不拆分当前行，新行追加在原逻辑行之后。
        #expect(view.engine.text == "alpha\n\nbeta")
        #expect(view.engine.selections == [.caret(at: 6)])
        #expect(view.engine.lineCount == 3)
    }

    @Test func keypadShiftEnterBehavesTheSame() throws {
        let view = makeView("alpha\nbeta", selections: [.caret(at: 4)])
        let event = try #require(returnEvent(modifiers: .shift, keyCode: 76))

        view.keyDown(with: event)

        #expect(view.engine.text == "alpha\n\nbeta")
        #expect(view.engine.selections == [.caret(at: 6)])
    }

    @Test func plainReturnKeepsSplittingCurrentLine() throws {
        let view = makeView("alpha\nbeta", selections: [.caret(at: 2)])
        let event = try #require(returnEvent(modifiers: []))

        view.keyDown(with: event)

        // 普通 Enter 仍是原有行为：在光标处拆分当前行。
        #expect(view.engine.text == "al\npha\nbeta")
        #expect(view.engine.selections == [.caret(at: 3)])
    }

    @Test func shiftReturnWithSelectionFallsBackToPlainReturn() throws {
        let selection = TextSelection(range: NSRange(location: 0, length: 2))
        let shifted = makeView("abc", selections: [selection])
        let plain = makeView("abc", selections: [selection])
        let shiftEvent = try #require(returnEvent(modifiers: .shift))
        let plainEvent = try #require(returnEvent(modifiers: []))

        shifted.keyDown(with: shiftEvent)
        plain.keyDown(with: plainEvent)

        // 有非空选区时不做行尾换行，完全回退到系统默认的 Return 处理。
        #expect(shifted.engine.text == plain.engine.text)
        #expect(shifted.engine.selections == plain.engine.selections)
    }

    // MARK: - 多光标命令

    @Test func selectNextAndAllOccurrences() {
        let view = makeView("foo foo foo", selections: [.caret(at: 0)])

        let first = view.selectNextOccurrence()
        #expect(first == .updated([
            TextSelection(range: NSRange(location: 0, length: 3))
        ]))
        #expect(view.engine.selections.count == 1)

        view.selectNextOccurrence()
        #expect(view.engine.selections == [
            TextSelection(range: NSRange(location: 0, length: 3)),
            TextSelection(range: NSRange(location: 4, length: 3)),
        ])

        view.selectAllOccurrences()
        #expect(view.engine.selections.count == 3)

        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.engine.text == "X X X")
        #expect(view.engine.selections == [
            .caret(at: 1), .caret(at: 3), .caret(at: 5),
        ])
    }

    @Test func addCursorsToSelectedLinesUsesUnifiedLineIndex() {
        let view = makeView(
            "a\nb\nc",
            selections: [TextSelection(range: NSRange(location: 0, length: 3))]
        )
        let result = view.addCursorsToSelectedLines()
        #expect(result == .updated([.caret(at: 1), .caret(at: 3)]))
        #expect(view.engine.selections == [.caret(at: 1), .caret(at: 3)])
    }

    // MARK: - 撤销与冻结

    @Test func undoAndRedoRestoreTextAndSelections() {
        let view = makeView("abc", selections: [.caret(at: 1)])
        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.engine.text == "aXbc")

        view.undo(nil)
        #expect(view.engine.text == "abc")
        #expect(view.engine.selections == [.caret(at: 1)])

        view.redo(nil)
        #expect(view.engine.text == "aXbc")
        #expect(view.engine.selections == [.caret(at: 2)])
    }

    @Test func editingFrozenRejectsTextChangesButAllowsMovement() {
        let view = makeView("abc", selections: [.caret(at: 0)])
        view.isEditable = false

        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        view.deleteBackward(nil)
        #expect(view.engine.text == "abc")

        view.moveRight(nil)
        #expect(view.engine.selections == [.caret(at: 1)])

        view.isEditable = true
        view.insertText(
            "Y",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.engine.text == "aYbc")
    }

    @Test func validateMenuItemReflectsSelectionAndHistory() {
        let view = makeView("abc", selections: [.caret(at: 0)])

        let copyItem = NSMenuItem(
            title: "Copy",
            action: #selector(LineaTextView.copy(_:)),
            keyEquivalent: ""
        )
        #expect(!view.validateUserInterfaceItem(copyItem))

        view.selectAll(nil)
        #expect(view.validateUserInterfaceItem(copyItem))

        let undoItem = NSMenuItem(
            title: "Undo",
            action: #selector(LineaTextView.undo(_:)),
            keyEquivalent: ""
        )
        #expect(!view.validateUserInterfaceItem(undoItem))
        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.validateUserInterfaceItem(undoItem))
    }

    // MARK: - 超长行

    @Test func editingAtEndOfMillionCharacterLine() {
        let text = String(repeating: "a", count: 1_000_000)
        let view = makeView(text, selections: [.caret(at: text.utf16.count)])

        view.insertText(
            "X",
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(view.engine.length == 1_000_001)
        #expect(view.engine.lineCount == 1)
        #expect(view.engine.selections == [.caret(at: 1_000_001)])
        #expect(view.frame.height == view.layoutEngine.lineHeight)
    }

    // MARK: - 选区同步

    @Test func selectionsFlowThroughEngine() {
        let view = makeView("alpha\nbeta")
        view.setSelections([
            .caret(at: 2),
            TextSelection(range: NSRange(location: 6, length: 4)),
        ])
        #expect(view.engine.selections == view.selections)
        #expect(view.selections.last?.range.length == 4)
    }

    // 键位事件经 NSTextInputContext 分发，无法在无 App 事件循环的 SPM 测试中稳定模拟；
    // 命令层与插入层分别由上面的直接调用覆盖，真实键入在 Phase 5 App 集成时人工验收。
}
