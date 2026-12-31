import AppKit
import SwiftUI

/// AppKit keeps the hosting controller alive between presentations. A close
/// notification, unlike SwiftUI's onDisappear, identifies the end of a visit.
@MainActor
final class QuotaPopoverSession: ObservableObject {
    @Published private(set) var presentation = 0
    private(set) var isClosing = false
    private var dismissingItem: QuotaProviderID?
    private var reopen: (@MainActor () -> Void)?

    func willClose(dismissingItem: QuotaProviderID? = nil) {
        isClosing = true
        self.dismissingItem = dismissingItem
    }

    /// While AppKit animates out, isShown is still true. A second toggle
    /// cancels a queued open, just as it would close an already open panel.
    func toggleDuringClose(from item: QuotaProviderID? = nil, _ open: @escaping @MainActor () -> Void) {
        guard isClosing else { return }
        // A transient popover can dismiss on mouse-down on the other
        // status item. Its mouse-up completes that click, not a new one.
        if let item, item == dismissingItem {
            dismissingItem = nil
            return
        }
        reopen = reopen == nil ? open : nil
    }

    func cancelReopen() { reopen = nil }

    func didClose() {
        let next = reopen
        reopen = nil
        dismissingItem = nil
        isClosing = false
        presentation &+= 1
        next?()
    }
}

enum QuotaPopoverLayout {
    static let contentWidth: CGFloat = 500
    static let maximumProviderViewportHeight: CGFloat = 480

    @MainActor
    static func install<Content: View>(
        _ contentViewController: NSHostingController<Content>,
        in popover: NSPopover
    ) {
        popover.contentViewController = contentViewController
        contentViewController.view.layoutSubtreeIfNeeded()
        resize(popover, toHeight: contentViewController.view.fittingSize.height)
    }

    @MainActor
    static func resize(_ popover: NSPopover, toHeight measuredHeight: CGFloat) {
        guard measuredHeight.isFinite, measuredHeight > 0 else { return }
        let contentSize = NSSize(width: contentWidth, height: ceil(measuredHeight))
        guard popover.contentSize != contentSize else { return }
        popover.contentSize = contentSize
    }
}

/// A single scroll tree whose viewport follows its actual content up to the
/// popover limit. Measuring inside the scroll view keeps overflowing content
/// unconstrained. Observe geometry directly so updating the viewport does not
/// feed its height back through a preference during provider layout updates.
struct QuotaPopoverScrollViewport<Content: View>: View {
    let content: Content
    @State private var contentHeight = QuotaPopoverLayout.maximumProviderViewportHeight

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .top)
                .onGeometryChange(for: CGFloat.self) { geometry in
                    ceil(geometry.size.height)
                } action: { height in
                    guard height.isFinite, height > 0, height != contentHeight else { return }
                    contentHeight = height
                }
        }
        .frame(height: min(contentHeight, QuotaPopoverLayout.maximumProviderViewportHeight), alignment: .top)
    }
}

@MainActor
final class QuotaPopoverHostingController<Content: View>: NSHostingController<Content> {
    private weak var popover: NSPopover?
    private var resizeScheduled = false

    func install(in popover: NSPopover) {
        self.popover = popover
        popover.contentViewController = self
        view.layoutSubtreeIfNeeded()
        synchronizeSize()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        scheduleSizeSynchronization()
    }

    func synchronizeSize() {
        guard let popover else { return }
        let idealSize = sizeThatFits(in: NSSize(
            width: QuotaPopoverLayout.contentWidth,
            height: .greatestFiniteMagnitude
        ))
        QuotaPopoverLayout.resize(popover, toHeight: idealSize.height)
    }

    private func scheduleSizeSynchronization() {
        guard popover != nil, !resizeScheduled else { return }
        resizeScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            resizeScheduled = false
            synchronizeSize()
        }
    }
}
