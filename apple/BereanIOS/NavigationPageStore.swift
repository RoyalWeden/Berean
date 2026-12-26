import Foundation

/// The history entry owns its compressed page. The eviction list only has
/// weak references, so a pop, tab close or abandoned Forward branch releases
/// the bytes even if that entry never reaches the cache's budget threshold.
final class NavigationPageStore {
    final class Page {
        fileprivate(set) var data: Data?
    }

    private struct Reference {
        weak var page: Page?
    }

    private var order: [Reference] = []
    private let countLimit: Int
    private let byteLimit: Int

    init(countLimit: Int = 48, byteLimit: Int = 10_000_000) {
        self.countLimit = countLimit
        self.byteLimit = byteLimit
    }

    var count: Int { order.reduce(0) { $0 + ($1.page?.data == nil ? 0 : 1) } }
    var bytes: Int { order.reduce(0) { $0 + ($1.page?.data?.count ?? 0) } }

    func discard(_ page: Page) {
        order.removeAll { $0.page == nil || $0.page === page }
        page.data = nil
    }

    func store(_ data: Data, in page: Page) {
        discard(page)
        guard !data.isEmpty, data.count <= min(4_000_000, byteLimit), countLimit > 0 else { return }
        while order.count >= countLimit || bytes + data.count > byteLimit {
            order.removeFirst().page?.data = nil
        }
        page.data = data
        order.append(Reference(page: page))
    }

    func trim(keeping adjacent: [Page] = []) {
        order.removeAll { reference in
            guard let page = reference.page else { return true }
            if adjacent.contains(where: { $0 === page }), (page.data?.count ?? 0) <= 1_000_000 { return false }
            page.data = nil
            return true
        }
    }
}
