import AppKit
import Foundation

/// 行号 ruler。
///
/// 只绘制当前可见行，不维护行号子视图；宽度随位数增长，最小 35pt。
/// 行号字体/颜色取自 `LineaTextView.theme`，随系统外观切换。
public final class LineNumberRulerView: NSRulerView {
    public private(set) weak var textView: LineaTextView?

    /// 行号与分隔线之间、行号与左边缘之间的留白。
    private let horizontalPadding: CGFloat = 6
    private let minimumThickness: CGFloat = 35

    /// 最近一次绘制覆盖的行范围，供测试确认没有遍历全文。
    public private(set) var lastVisibleLineRange: Range<Int> = 1..<1

    /// 滚动引起的标脏次数，供测试确认 AppKit 回归 workaround 已接线。
    private(set) var scrollRedrawCount = 0

    private var clipBoundsObservation: NSObjectProtocol?

    public init(scrollView: NSScrollView, textView: LineaTextView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)

        clientView = textView
        ruleThickness = minimumThickness
        scrollView.verticalRulerView = self
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        textView.lineNumberRuler = self

        // 系统 banner 式 ruler 会在自身边界外绘制装饰线和背景，进而盖住
        // 窗口上方的标签栏；把 ruler 图层裁剪到自身范围。
        wantsLayer = true
        layer?.masksToBounds = true

        observeClipViewBounds(of: scrollView)
        refresh()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let clipBoundsObservation {
            NotificationCenter.default.removeObserver(clipBoundsObservation)
        }
    }

    /// macOS 12.2 起 NSRulerView 在垂直滚动时不再自动调用
    /// `drawHashMarksAndLabels(in:)`（Apple 反馈 FB10026850），
    /// 行号会停留在滚动前的内容。监听 clip view 的 bounds 变化主动标脏，
    /// 用一次轻量重绘补回系统本应完成的工作。
    private func observeClipViewBounds(of scrollView: NSScrollView) {
        let clipView = scrollView.contentView
        clipView.postsBoundsChangedNotifications = true
        clipBoundsObservation = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: clipView,
            queue: nil
        ) { [weak self] _ in
            // 只标脏，不排版、不测量：绘制时仍只遍历可见行。
            self?.needsDisplay = true
            self?.scrollRedrawCount += 1
        }
    }

    public override var isFlipped: Bool { true }

    /// 主题或行数变化后刷新宽度与内容。
    public func refresh() {
        guard let textView else { return }
        let theme = textView.theme
        let digitWidth = ("0" as NSString).size(
            withAttributes: [.font: theme.lineNumberFont]
        ).width
        let digits = max(2, String(max(1, textView.layoutEngine.lineCount)).count)
        let desired = max(
            minimumThickness,
            ceil(CGFloat(digits) * digitWidth) + horizontalPadding * 2
        )
        if abs(ruleThickness - desired) > 0.5 {
            ruleThickness = desired
            // 行号宽度变化会改变实际可视宽度；窗口内实时重算视口，
            // 避免文档仍按旧宽度排版而多出滚动条。
            if textView.window != nil {
                textView.syncViewportWidthFromScrollView()
            }
        }
        needsDisplay = true
    }

    /// 行号在行带内垂直居中。
    ///
    /// 正文字形框中心同样位于 `lineTop + lineHeight / 2`，因此行号与
    /// 正文共享中心线；这里只使用主题度量，不创建文本 CTLine。
    static func lineNumberOriginY(
        lineTop: CGFloat,
        lineHeight: CGFloat,
        numberHeight: CGFloat
    ) -> CGFloat {
        lineTop + (lineHeight - numberHeight) / 2
    }

    public override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView,
              let context = NSGraphicsContext.current?.cgContext
        else {
            return
        }

        let theme = textView.theme
        let layout = textView.layoutEngine
        let bounds = self.bounds

        // 脏矩形必须与 ruler 自身范围求交：AppKit（macOS 26 的 banner 式 ruler）
        // 会传入覆盖整个滚动视图的 rect，例如 (0, -64, 900, 600)。若不裁剪，
        // 白色背景和分隔线会画到行号栏外，把上方标签栏整条盖住。
        let dirtyRect = bounds.intersection(rect)
        guard !dirtyRect.isEmpty else { return }

        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: bounds)

        // 背景只填裁剪后的脏区域，既避免滚动时重绘整条 ruler，也不会越界。
        context.setFillColor(theme.background.cgColor)
        context.fill(dirtyRect)

        // 文档坐标 -> ruler 坐标。滚动后 textView 原点位于 ruler 可见区域上方。
        let relativePoint = convert(NSPoint.zero, from: textView)
        // documentVisibleRect 是文档视图坐标中的可见区域，滚动后仍然正确；
        // clip view 的 bounds 是自身坐标，滚动偏移非零时不能当文档坐标用。
        // 视图尚未进入窗口/布局时依次退回 textView.visibleRect 和 bounds，
        // 保证首帧和离屏绘制也能得到正确行范围。
        let visibleRect: CGRect
        if let documentVisible = scrollView?.documentVisibleRect,
           documentVisible.width > 0,
           documentVisible.height > 0
        {
            visibleRect = documentVisible
        } else if !textView.visibleRect.isEmpty {
            visibleRect = textView.visibleRect
        } else {
            visibleRect = textView.bounds
        }
        let visibleLines = layout.lines(in: visibleRect)
        lastVisibleLineRange = visibleLines
        guard !visibleLines.isEmpty else { return }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: theme.lineNumberFont,
            .foregroundColor: theme.lineNumber,
        ]

        for lineNumber in visibleLines {
            let text = String(lineNumber) as NSString
            let textSize = text.size(withAttributes: attributes)
            let lineY = layout.y(forLine: lineNumber) + relativePoint.y
            let x = bounds.width - horizontalPadding - textSize.width
            let y = Self.lineNumberOriginY(
                lineTop: lineY,
                lineHeight: layout.lineHeight,
                numberHeight: textSize.height
            )
            text.draw(at: NSPoint(x: x, y: y), withAttributes: attributes)
        }

        // 右侧分隔线，与编辑器内容区分；高度同样限制在 ruler 范围内。
        context.setFillColor(theme.lineNumberSeparator.cgColor)
        context.fill(
            CGRect(
                x: bounds.maxX - 1,
                y: dirtyRect.minY,
                width: 1,
                height: dirtyRect.height
            )
        )
    }
}
