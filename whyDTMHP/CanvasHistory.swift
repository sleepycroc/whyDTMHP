import AppKit

@MainActor
final class CanvasUndoManager: UndoManager {
    // A gesture spans mouse events, so a command must not replay an older step
    // between capturing this gesture's before and after snapshots.
    fileprivate var groupIsOpen = false

    override var canUndo: Bool { !groupIsOpen && super.canUndo }
    override var canRedo: Bool { !groupIsOpen && super.canRedo }

    override func undo() {
        guard !groupIsOpen else { return }
        super.undo()
    }

    override func undoNestedGroup() {
        guard !groupIsOpen else { return }
        super.undoNestedGroup()
    }

    override func redo() {
        guard !groupIsOpen else { return }
        super.redo()
    }
}

@MainActor
final class CanvasHistory {
    private enum Snapshot {
        case region(CGRect, before: HistoryBitmap, after: HistoryBitmap)
        case bitmap(before: HistoryBitmap, after: HistoryBitmap)

        init(_ edit: Canvas.StagedEdit) {
            self = .region(edit.rect, before: HistoryBitmap(edit.before), after: HistoryBitmap(edit.after))
        }

        var byteCount: Int {
            switch self {
            case let .region(_, before, after), let .bitmap(before, after): before.byteCount + after.byteCount
            }
        }

        @MainActor
        func apply(to canvas: Canvas, forward: Bool) {
            switch self {
            case let .region(rect, before, after):
                canvas.edit(dirtyRect: rect) { context in
                    context.setBlendMode(.copy)
                    context.translateBy(x: rect.minX, y: rect.maxY)
                    context.scaleBy(x: 1, y: -1)
                    context.draw((forward ? after : before).image, in: CGRect(origin: .zero, size: rect.size))
                }
            case let .bitmap(before, after):
                do {
                    try canvas.replace(with: (forward ? after : before).image)
                } catch {
                    preconditionFailure("Cannot restore the canvas bitmap: \(error)")
                }
            }
        }
    }

    // A distinct target lets UndoManager evict exactly one step from its stacks.
    private final class Step {
        let name: String
        var snapshots: [Snapshot] = []
        var byteCount = 0
        var exceedsCap = false

        init(name: String) { self.name = name }
    }

    private let canvas: Canvas
    private let manager: UndoManager
    private let byteCap: Int
    private let onUnrecordedChange: () -> Void
    private var undoSteps: [Step] = []
    private var redoSteps: [Step] = []
    private var pending: Step?
    private var replaying = false
    private(set) var storedBytes = 0

    init(canvas: Canvas, document: NSDocument, byteCap: Int = 32 * 1024 * 1024) {
        guard let manager = document.undoManager else {
            preconditionFailure("Canvas history requires the document's undo manager")
        }
        precondition(byteCap >= 0)
        self.canvas = canvas
        self.manager = manager
        self.byteCap = byteCap
        onUnrecordedChange = { [weak document] in document?.updateChangeCount(.changeDone) }
        manager.groupsByEvent = false

        canvas.onEdit = { [weak self] rect, before, after in
            guard let self, isRecording else { return }
            record(Snapshot(.init(rect: rect, before: before, after: after)), name: "Edit Canvas")
        }
        canvas.onReplace = { [weak self] before, after in
            guard let self, isRecording else { return }
            record(.bitmap(before: HistoryBitmap(before), after: HistoryBitmap(after)), name: "Replace Canvas")
        }
        canvas.onRecordRequiredEdit = { [weak self] edit, name in self?.recordRequired(edit, name: name) ?? false }
        canvas.onBeginGroup = { [weak self] name in self?.begin(name) }
        canvas.onEndGroup = { [weak self] in self?.end() }
    }

    func canRecordResize(to size: CGSize) throws(Canvas.BitmapError) -> Bool {
        let before = canvas.bitmapByteCount
        guard manager.isUndoRegistrationEnabled, before <= byteCap else { return false }
        return try Canvas.bitmapByteCount(for: size) <= byteCap - before
    }

    private var isRecording: Bool { !replaying && manager.isUndoRegistrationEnabled }

    private func recordRequired(_ edit: Canvas.StagedEdit, name: String) -> Bool {
        guard isRecording, pending?.exceedsCap != true else { return false }
        let snapshot = Snapshot(edit)
        guard snapshot.byteCount <= byteCap - (pending?.byteCount ?? 0) else { return false }
        record(snapshot, name: name)
        return true
    }

    private func begin(_ name: String) {
        precondition(pending == nil, "Canvas groups cannot be nested")
        pending = Step(name: name)
        (manager as? CanvasUndoManager)?.groupIsOpen = true
    }

    private func end() {
        guard let step = pending else { return }
        pending = nil
        (manager as? CanvasUndoManager)?.groupIsOpen = false
        commit(step)
    }

    private func record(_ snapshot: Snapshot, name: String) {
        let step = pending ?? Step(name: name)
        guard !step.exceedsCap else { return }
        if step.snapshots.isEmpty {
            for redo in redoSteps { discard(redo) }
            redoSteps.removeAll()
        }

        let bytes = snapshot.byteCount
        if bytes > byteCap - step.byteCount {
            // An unrecorded edit is a barrier: older patches may overlap it or
            // belong to a different bitmap size.
            for undo in undoSteps { discard(undo) }
            undoSteps.removeAll()
            step.exceedsCap = true
            discard(step)
        } else {
            while bytes > byteCap - storedBytes {
                discard(undoSteps.removeFirst())
            }
            step.snapshots.append(snapshot)
            step.byteCount += bytes
            storedBytes += bytes
        }
        if pending == nil { commit(step) }
    }

    private func discard(_ step: Step) {
        manager.removeAllActions(withTarget: step)
        storedBytes -= step.byteCount
        step.snapshots.removeAll()
        step.byteCount = 0
    }

    private func commit(_ step: Step) {
        if !manager.isUndoRegistrationEnabled {
            discard(step)
        } else if step.exceedsCap {
            onUnrecordedChange()
        } else if !step.snapshots.isEmpty {
            undoSteps.append(step)
            manager.beginUndoGrouping()
            register(step, forward: false)
            manager.endUndoGrouping()
        }
    }

    private func register(_ step: Step, forward: Bool) {
        manager.registerUndo(withTarget: step) { [weak self] step in
            self?.replay(step, forward: forward)
        }
        manager.setActionName(step.name)
    }

    private func replay(_ step: Step, forward: Bool) {
        replaying = true
        defer { replaying = false }

        if forward {
            redoSteps.removeLast()
            undoSteps.append(step)
            for snapshot in step.snapshots { snapshot.apply(to: canvas, forward: true) }
        } else {
            undoSteps.removeLast()
            redoSteps.append(step)
            for snapshot in step.snapshots.reversed() { snapshot.apply(to: canvas, forward: false) }
        }
        register(step, forward: !forward)
    }
}
