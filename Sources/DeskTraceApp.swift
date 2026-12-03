import SwiftUI
import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = DeskModel()
    var openLibrary: (() -> Void)?
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var phaseObservation: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.target = self
        item.button?.action = #selector(toggleStatusMenu)
        popover.behavior = .transient
        let menu = StatusMenu(model: model) { [weak self] in
            self?.popover.performClose(nil)
            self?.openLibrary?()
            NSApp.activate(ignoringOtherApps: true)
        }
        let host = NSHostingController(rootView: menu)
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        phaseObservation = model.$phase.sink { [weak self] phase in
            guard let button = self?.statusItem?.button else { return }
            button.image = phase == .armed ? DeskTraceBrand.armedMenuIcon : DeskTraceBrand.menuIcon
            button.setAccessibilityLabel("자리기록 · " + phase.status)
        }
    }

    @objc private func toggleStatusMenu() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { model.shutDown() }
}

@main
struct DeskTraceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("자리기록", id: "library") {
            LibraryScene(delegate: delegate)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: GalleryLayout.standardOpeningHeight(windowWidth: 1000))
        .windowResizability(.contentSize)
    }
}

private struct LibraryScene: View {
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        library.onAppear {
            delegate.openLibrary = { [openWindow] in openWindow(id: "library") }
        }
    }

    @ViewBuilder
    private var library: some View {
        if #available(macOS 15, *) {
            LibraryView(model: delegate.model).containerBackground(.clear, for: .window)
        } else {
            LibraryView(model: delegate.model)
        }
    }
}

struct StatusMenu: View {
    @ObservedObject var model: DeskModel
    let openLibrary: () -> Void
    @State private var settings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { model.active }, set: { desired in
                if desired && !model.cameraOn && !model.inputOn { settings = true }
                else if desired != model.active { model.toggle() }
            })) {
                Text(model.status).fontWeight(.medium).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .accessibilityIdentifier("status.detection")
            .popover(isPresented: $settings, arrowEdge: .bottom) { MonitorSettings(model: model) }

            if let notice = model.notice {
                Text(notice).font(.callout).foregroundStyle(.secondary)
                if let url = model.permissionSettingsURL { Link("권한 설정", destination: url) }
            }

            Divider()
            HStack {
                Button("기록 보기", action: openLibrary)
                Spacer()
                Button("자리기록 종료") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 248)
    }
}
