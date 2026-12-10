import AppKit
import Combine
import CoreText

@MainActor
final class TextTool: Tool {
    private struct Draft {
        let origin: CGPoint
        var text = ""
    }

    let key: Character = "t"
    let symbolName = "textformat"
    let name = "Text"
    let sizeUnit: ToolSizeUnit? = .points
    let pointerStyle = ToolPointerStyle.iBeam

    private var draft: Draft? {
        didSet {
            if draft == nil {
                sizeObservation = nil
                toolObservation = nil
            }
        }
    }
    private weak var state: ToolState?
    private var mouseGestureOpen = false
    private var sizeObservation: AnyCancellable?
    private var toolObservation: AnyCancellable?

    var capturesKeyboard: Bool { draft != nil }

    func mouseDown(_ event: ToolEvent, _ context: ToolContext) {
        mouseGestureOpen = true
        guard draft?.origin != event.point else { return }
        commit(context)
        state = context.state
        draft = Draft(origin: event.point)
        // The context holds the state and canvas strongly; the invalidation closure holds the view weakly.
        let invalidate = context.invalidateOverlayRect
        sizeObservation = context.state.$textSize.dropFirst().sink { [weak self] textSize in
            self?.invalidateDraft(resizedTo: textSize, invalidate)
        }
        // Like a floating selection, an open draft is committed when another tool takes over.
        toolObservation = context.state.$currentTool.dropFirst()
            .sink { [weak self, weak canvas = context.canvas] next in
                guard let self, let canvas, next !== self, let draft, let state else { return }
                invalidate(Line(draft, state: state).overlayBounds)
                commit(to: canvas)
            }
        context.invalidateOverlay()
    }

    /// `$textSize` publishes before the stored value changes, so the state still holds the old size.
    private func invalidateDraft(resizedTo textSize: Int, _ invalidate: (CGRect) -> Void) {
        guard let draft, let state else { return }
        for size in [state.textSize, textSize] {
            invalidate(Line(draft, color: state.primaryColor, textSize: size).overlayBounds)
        }
    }

    func mouseDragged(_ event: ToolEvent, _ context: ToolContext) {}

    func mouseUp(_ event: ToolEvent, _ context: ToolContext) {
        cancelGesture(context)
    }

    func cancelGesture(_ context: ToolContext) {
        mouseGestureOpen = false
    }

    func keyDown(_ event: NSEvent, _ context: ToolContext) -> Bool {
        guard var draft, event.modifierFlags.intersection([.command, .control]).isEmpty,
              let characters = event.characters else { return false }

        switch characters {
        case "\r", "\n", "\u{3}":
            commit(context)
        case "\u{1B}":
            self.draft = nil
        case "\u{7F}", "\u{8}":
            if !draft.text.isEmpty { draft.text.removeLast() }
            self.draft = draft
        default:
            let printable = characters.filter { character in
                !character.isNewline && character.unicodeScalars.allSatisfy {
                    !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value)
                }
            }
            guard !printable.isEmpty else { return false }
            draft.text += printable
            self.draft = draft
        }
        context.invalidateOverlay()
        return true
    }

    func drawOverlay(in context: CGContext) {
        guard let draft, let state else { return }
        let line = Line(draft, state: state)
        line.draw(in: context)
        context.setFillColor(line.color)
        context.fill(line.caret)
    }

    private func commit(_ context: ToolContext) {
        commit(to: context.canvas)
    }

    private func commit(to canvas: Canvas) {
        guard let draft else { return }
        self.draft = nil
        guard let state else { return }
        let line = Line(draft, state: state)
        let dirtyRect = line.inkBounds.intersection(canvas.bounds)
        guard !dirtyRect.isEmpty else { return }

        // A click already owns a group in CanvasView; Return or a tool switch outside a gesture owns its own.
        let ownsGroup = !mouseGestureOpen
        if ownsGroup { canvas.beginGroup(name: name) }
        defer { if ownsGroup { canvas.endGroup() } }
        canvas.edit(dirtyRect: dirtyRect) { line.draw(in: $0) }
    }

    @MainActor
    private struct Line {
        let color: CGColor
        let caret: CGRect
        let inkBounds: CGRect
        private let glyphs: CTLine
        private let baseline: CGPoint

        var overlayBounds: CGRect { inkBounds.union(caret).insetBy(dx: -1, dy: -1).integral }

        init(_ draft: Draft, state: ToolState) {
            self.init(draft, color: state.primaryColor, textSize: state.textSize)
        }

        init(_ draft: Draft, color: NSColor, textSize: Int) {
            let font = NSFont.systemFont(ofSize: CGFloat(textSize))
            self.color = color.cgColor
            let attributed = NSAttributedString(string: draft.text, attributes: [
                .font: font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ])
            glyphs = CTLineCreateWithAttributedString(attributed)
            baseline = CGPoint(x: draft.origin.x, y: draft.origin.y + font.ascender)
            let end = CTLineGetOffsetForStringIndex(glyphs, attributed.length, nil)
            caret = CGRect(x: baseline.x + end, y: draft.origin.y,
                           width: 1, height: font.ascender - font.descender)
            let ink = CTLineGetImageBounds(glyphs, nil)
            inkBounds = ink.isEmpty ? .null : CGRect(
                x: baseline.x + ink.minX, y: baseline.y - ink.maxY,
                width: ink.width, height: ink.height
            ).insetBy(dx: -1, dy: -1).integral
        }

        func draw(in context: CGContext) {
            context.saveGState()
            defer { context.restoreGState() }
            context.translateBy(x: baseline.x, y: baseline.y)
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            context.textPosition = .zero
            CTLineDraw(glyphs, context)
        }
    }
}
