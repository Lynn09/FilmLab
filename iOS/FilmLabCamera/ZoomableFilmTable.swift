// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit

final class FilmTableViewport: ObservableObject {
    @Published private(set) var visibleRect: CGRect = .zero
    @Published private(set) var overviewZoom: CGFloat?
    private weak var scrollView: UIScrollView?
    private weak var contentView: UIView?
    private var pendingRect = CGRect.zero
    private var scheduled = false

    func attach(scrollView: UIScrollView, contentView: UIView) {
        self.scrollView = scrollView
        self.contentView = contentView
        refresh()
    }

    var zoomScale: CGFloat { scrollView?.zoomScale ?? 1 }

    func finishZoom(at zoom: CGFloat) {
        let value: CGFloat? = zoom <= 0.72 ? zoom : nil
        if overviewZoom != value { overviewZoom = value }
    }

    func rectInViewport(_ rect: CGRect) -> CGRect? {
        guard let scrollView, let contentView else { return nil }
        return contentView.convert(rect, to: scrollView)
            .offsetBy(dx: -scrollView.bounds.minX, dy: -scrollView.bounds.minY)
    }

    func refresh() {
        guard let scrollView, let contentView else { return }
        pendingRect = contentView.convert(scrollView.bounds, from: scrollView)
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scheduled = false
            if self.visibleRect != self.pendingRect { self.visibleRect = self.pendingRect }
        }
    }
}

struct ZoomableFilmTable<Content: View>: UIViewControllerRepresentable {
    let size: CGSize
    let viewport: FilmTableViewport
    let content: Content

    init(size: CGSize, viewport: FilmTableViewport, @ViewBuilder content: () -> Content) {
        self.size = size
        self.viewport = viewport
        self.content = content()
    }

    func makeUIViewController(context: Context) -> FilmTableScrollController<Content> {
        FilmTableScrollController(content: content, size: size, viewport: viewport)
    }

    func updateUIViewController(_ controller: FilmTableScrollController<Content>, context: Context) {
        controller.update(content: content, size: size)
    }
}

final class FilmTableScrollController<Content: View>: UIViewController, UIScrollViewDelegate {
    private let scrollView = UIScrollView()
    private let hosting: UIHostingController<Content>
    private let viewport: FilmTableViewport
    private var contentSize: CGSize
    private var dragX: CGFloat?
    private var resizing = false

    init(content: Content, size: CGSize, viewport: FilmTableViewport) {
        hosting = UIHostingController(rootView: content)
        contentSize = size
        self.viewport = viewport
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override func loadView() { view = scrollView }

    override func viewDidLoad() {
        super.viewDidLoad()
        scrollView.delegate = self
        scrollView.minimumZoomScale = 0.5
        scrollView.maximumZoomScale = 3
        scrollView.bouncesZoom = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.accessibilityIdentifier = "film-table"
        scrollView.backgroundColor = .clear
        addChild(hosting)
        hosting.view.backgroundColor = .clear
        hosting.view.frame = CGRect(origin: .zero, size: contentSize)
        scrollView.addSubview(hosting.view)
        hosting.didMove(toParent: self)
        scrollView.contentSize = contentSize
        viewport.attach(scrollView: scrollView, contentView: hosting.view)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        centerSmallTable()
        viewport.refresh()
    }

    func update(content: Content, size: CGSize) {
        hosting.rootView = content
        guard isViewLoaded else { contentSize = size; return }
        guard size != contentSize else { return }
        resizing = true
        defer { resizing = false }
        dragX = nil
        let zoom = scrollView.zoomScale
        let offset = scrollView.contentOffset
        // Resize the untransformed canvas and restore the user's viewport.
        scrollView.setZoomScale(1, animated: false)
        contentSize = size
        hosting.view.frame = CGRect(origin: .zero, size: size)
        scrollView.contentSize = size
        scrollView.setZoomScale(zoom, animated: false)
        centerSmallTable()
        let inset = scrollView.contentInset
        let maxX = max(-inset.left, scrollView.contentSize.width - scrollView.bounds.width + inset.right)
        let maxY = max(-inset.top, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
        scrollView.contentOffset = CGPoint(x: min(maxX, max(-inset.left, offset.x)),
                                           y: min(maxY, max(-inset.top, offset.y)))
        viewport.refresh()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { hosting.view }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        dragX = scrollView.isZooming ? nil : scrollView.contentOffset.x
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if let dragX, !scrollView.isZooming, scrollView.contentOffset.x != dragX {
            scrollView.contentOffset.x = dragX
        }
        viewport.refresh()
    }
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        if let dragX { targetContentOffset.pointee.x = dragX }
    }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { dragX = nil }
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { dragX = nil }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { dragX = nil }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        guard !resizing else { return }
        viewport.finishZoom(at: scale)
    }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerSmallTable()
        viewport.refresh()
    }

    private func centerSmallTable() {
        let horizontal = max(0, (scrollView.bounds.width - scrollView.contentSize.width) / 2)
        let vertical = max(0, (scrollView.bounds.height - scrollView.contentSize.height) / 2)
        let inset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if scrollView.contentInset != inset { scrollView.contentInset = inset }
    }
}
