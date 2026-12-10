import AppKit

final class DocumentView: NSView {
    let canvasView: CanvasView
    private let toolBar: ToolBar
    private let statusBar: StatusBar

    init(canvas: Canvas, toolState: ToolState) {
        canvasView = CanvasView(canvas: canvas, toolState: toolState)
        toolBar = ToolBar(context: canvasView.toolContext)
        statusBar = StatusBar(state: toolState)
        super.init(frame: NSRect(origin: .zero, size: Chrome.contentSize(for: canvas.bounds.size)))
        addSubview(canvasView)
        addSubview(toolBar)
        addSubview(statusBar)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("DocumentView requires a canvas and tool state")
    }

    @objc func showColors(_ sender: Any?) {
        statusBar.showPrimaryColorPanel()
    }

    override func layout() {
        super.layout()
        let workHeight = max(0, bounds.height - Chrome.statusBarHeight)
        toolBar.frame = NSRect(x: 0, y: Chrome.statusBarHeight,
                               width: Chrome.toolBarWidth, height: workHeight)
        canvasView.frame = NSRect(x: Chrome.toolBarWidth, y: Chrome.statusBarHeight,
                                  width: max(0, bounds.width - Chrome.toolBarWidth), height: workHeight)
        statusBar.frame = NSRect(x: 0, y: 0, width: bounds.width, height: Chrome.statusBarHeight)
    }
}
