extension PaneLayout {
    /// The available length excludes the handle itself. A nested split has
    /// its own origin and length, independent of the outer window's size.
    public struct Handle: Equatable, Sendable, Identifiable {
        public let id: String
        public let axis: Axis
        public let x: Double
        public let y: Double
        public let size: Size
        public let length: Double
        public let fraction: Double

        public func moved(by points: Double) -> Double { fraction + points / length }
    }

    /// Fit the whole tree, allowing a child divider to move when its parent
    /// shrinks. The requested fraction can overshoot either edge during a drag.
    /// This is a projection. A temporary inspector need not erase preferred sizes.
    public func fitted(in viewport: Size, minimums: [String: Size], divider: Double = 8,
                       moving: (id: String, fraction: Double)? = nil) throws -> (layout: Self, handles: [Handle]) {
        guard viewport.width.isFinite, viewport.height.isFinite, viewport.width > 0, viewport.height > 0,
              divider.isFinite, divider >= 0 else { throw Failure.invalidSize }
        guard moving?.fraction.isFinite != false else { throw Failure.invalidFraction }

        var sizes = [String: Size]()
        func measure(_ node: Node) throws -> Size {
            switch node {
            case let .leaf(id, tab):
                guard let size = minimums[tab] else { throw Failure.missingMinimum }
                guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { throw Failure.invalidSize }
                sizes[id] = size
                return size
            case let .split(id, axis, _, first, second):
                let a = try measure(first), b = try measure(second)
                let size = axis == .horizontal
                    ? Size(width: a.width + divider + b.width, height: max(a.height, b.height))
                    : Size(width: max(a.width, b.width), height: a.height + divider + b.height)
                sizes[id] = size
                return size
            }
        }
        var handles = [Handle]()
        func place(_ node: Node, x: Double, y: Double, size: Size) throws -> Node {
            guard case let .split(id, axis, preferred, first, second) = node else { return node }
            guard let a = sizes[first.id], let b = sizes[second.id] else { throw Failure.missingMinimum }
            let across = axis == .horizontal
            let length = (across ? size.width : size.height) - divider
            let start = across ? a.width : a.height
            let end = length - (across ? b.width : b.height)
            let requested = moving.flatMap { $0.id == id ? $0.fraction : nil } ?? preferred
            let fraction = min(max(requested, start / length), end / length)
            let offset = length * fraction
            let handleX = x + (across ? offset : 0)
            let handleY = y + (across ? 0 : offset)
            let gap = Size(width: across ? divider : size.width, height: across ? size.height : divider)
            handles.append(Handle(id: id, axis: axis, x: handleX, y: handleY, size: gap, length: length, fraction: fraction))
            let left = Size(width: across ? offset : size.width, height: across ? size.height : offset)
            let right = Size(width: across ? length - offset : size.width, height: across ? size.height : length - offset)
            return try .split(id: id, axis: axis, fraction: fraction,
                              first: place(first, x: x, y: y, size: left),
                              second: place(second, x: handleX + (across ? divider : 0),
                                            y: handleY + (across ? 0 : divider), size: right))
        }
        let result: Self
        if let root {
            let minimum = try measure(root)
            guard viewport.width >= minimum.width, viewport.height >= minimum.height else { throw Failure.insufficientSpace }
            result = try Self(root: place(root, x: 0, y: 0, size: viewport), focusedPaneID: focusedPaneID)
        } else { result = self }
        if let moving, !handles.contains(where: { $0.id == moving.id }) { throw Failure.missingSplit }
        return (result, handles)
    }
}
