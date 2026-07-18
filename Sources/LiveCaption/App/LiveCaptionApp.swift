import AppKit
import SwiftUI

@main
struct LiveCaptionApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Live Caption", id: "main") {
            MainControlView(model: model)
                .frame(minWidth: 720, minHeight: 700)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandMenu("Capture") {
                Button("Select Subtitle Area…") {
                    model.selectRegion()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                if model.isCapturing {
                    Button("Stop Capture") {
                        model.stopCapture()
                    }
                    .keyboardShortcut(".", modifiers: [.command])
                } else {
                    Button("Start Capture") {
                        model.startCapture()
                    }
                    .keyboardShortcut(.space, modifiers: [.command])
                    .disabled(!model.canStart)
                }

                Divider()

                Button(model.isCaptionPanelVisible ? "Hide Caption Panel" : "Show Caption Panel") {
                    if model.isCaptionPanelVisible {
                        model.hideCaptionPanel()
                    } else {
                        model.showCaptionPanel()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button(
                    model.captionPanelMode == .placement
                        ? "Use Caption Watching Mode"
                        : "Place Caption Panel"
                ) {
                    if model.captionPanelMode == .placement {
                        model.watchCaptionPanel()
                    } else {
                        model.placeCaptionPanel()
                    }
                }
            }

            CommandGroup(replacing: .help) {
                Button("Live Caption Help") {
                    ProductLinks.open(.documentation)
                }
                .keyboardShortcut("?", modifiers: [.command])

                Divider()

                Button("Report an Issue…") {
                    ProductLinks.open(.issues)
                }

                Button("View Project on GitHub") {
                    ProductLinks.open(.repository)
                }
            }
        }

        Settings {
            ProviderSettingsView(model: model)
                .tint(LiveCaptionBrand.accent)
        }
    }
}

private enum ProductLinks {
    case repository
    case documentation
    case issues

    private var url: URL {
        switch self {
        case .repository:
            URL(string: "https://github.com/sgjche/live-caption-macos")!
        case .documentation:
            URL(string: "https://github.com/sgjche/live-caption-macos#readme")!
        case .issues:
            URL(string: "https://github.com/sgjche/live-caption-macos/issues/new/choose")!
        }
    }

    static func open(_ link: ProductLinks) {
        NSWorkspace.shared.open(link.url)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
