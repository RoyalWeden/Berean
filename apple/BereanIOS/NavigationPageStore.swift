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

/// Keep the actual outgoing page available for a reversal while its JPEG
/// is being written. One running job and the newest waiting page bound the
/// transient cost to two 1.2 megapixel snapshots, even during rapid navigation.
/// No worker owns a history entry. A trimmed, popped or replaced entry cannot
/// be resurrected by an old encode finishing late.
@MainActor
final class NavigationPageImages<Image: Sendable> {
    typealias Page = NavigationPageStore.Page

    private struct Pending {
        weak var page: Page?
        let image: Image
    }

    private let store: NavigationPageStore
    private let encode: @Sendable (Image) -> Data?
    private var running: Pending?
    private var waiting: Pending?
    private(set) var encoding = false

    init(store: NavigationPageStore = NavigationPageStore(), encode: @escaping @Sendable (Image) -> Data?) {
        self.store = store
        self.encode = encode
    }

    var count: Int { store.count }
    var bytes: Int { store.bytes }
    var pendingCount: Int { (running == nil ? 0 : 1) + (waiting == nil ? 0 : 1) }

    func pending(in page: Page) -> Image? {
        if running?.page === page { return running?.image }
        if waiting?.page === page { return waiting?.image }
        return nil
    }

    func capture(_ image: Image, in page: Page) {
        discard(page)
        let job = Pending(page: page, image: image)
        if encoding { waiting = job }
        else { start(job) }
    }

    /// A cross-space visit captures before leaving the old Space. Recording
    /// a duplicate then retains the original stack entry rather than the copy.
    func reuse(from source: Page, in saved: Page) -> Bool {
        if source === saved { return source.data != nil || pending(in: source) != nil }
        if running?.page === source {
            discard(saved)
            running?.page = saved
        } else if waiting?.page === source {
            discard(saved)
            waiting?.page = saved
        } else if let data = source.data {
            discard(saved)
            store.discard(source)
            store.store(data, in: saved)
        } else {
            return false
        }
        return true
    }

    func discard(_ page: Page) {
        if running?.page === page { running = nil }
        if waiting?.page === page { waiting = nil }
        store.discard(page)
    }

    func trim(keeping adjacent: [Page] = []) {
        running = nil
        waiting = nil
        store.trim(keeping: adjacent)
    }

    private func start(_ job: Pending) {
        guard job.page != nil else { return }
        running = job
        encoding = true
        let encode = self.encode
        let image = job.image
        let task = Task.detached(priority: .userInitiated) { encode(image) }
        Task { [weak self] in
            let data = await task.value
            self?.finish(data)
        }
    }

    private func finish(_ data: Data?) {
        if let page = running?.page, let data { store.store(data, in: page) }
        running = nil
        encoding = false
        if let next = waiting {
            waiting = nil
            start(next)
        }
    }
}
