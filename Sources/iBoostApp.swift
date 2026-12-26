import SwiftUI
import WebKit
import UIKit

@main
struct iBoostApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        WindowGroup {
            ContentView()
                .statusBarHidden(true)
                .ignoresSafeArea()
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return .landscape
    }
    func applicationDidFinishLaunching(_ application: UIApplication) {
        UIApplication.shared.isIdleTimerDisabled = true
    }
}

final class VirtualGamepadState: ObservableObject {
    @Published var showControls = true
    @Published var editLayout = false
    @Published var showMenu = false
    @Published var rightSensitivity: Double = 1.0
    @Published var currentURL: String = "https://boosteroid.com"

    var buttons = [Bool](repeating: false, count: 17)
    var axes = [Double](repeating: 0.0, count: 4)

    func jsonPayload() -> String {
        let btnStr = buttons.map { $0 ? "1" : "0" }.joined(separator: ",")
        let axStr = axes.map { String(format: "%.4f", $0) }.joined(separator: ",")
        return "{\"b\":[\(btnStr)],\"a\":[\(axStr)]}"
    }
}

struct ContentView: View {
    @StateObject private var pad = VirtualGamepadState()
    @State private var reloadTrigger = UUID()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebViewContainer(pad: pad, reloadTrigger: reloadTrigger)
                .ignoresSafeArea()

            if pad.showControls {
                MoonlightOverlayView(pad: pad)
                    .ignoresSafeArea()
            }

            VStack {
                HStack(spacing: 10) {
                    Button(action: { withAnimation { pad.showMenu.toggle() } }) {
                        Image(systemName: pad.showMenu ? "xmark.circle.fill" : "gamecontroller.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
                    }

                    if pad.showMenu {
                        HStack(spacing: 8) {
                            Button(pad.showControls ? "Hide Pad" : "Show Pad") {
                                pad.showControls.toggle()
                            }
                            Button(pad.editLayout ? "Done Edit" : "Move Btns") {
                                pad.editLayout.toggle()
                            }
                            .foregroundColor(pad.editLayout ? .yellow : .white)

                            Button("Reload") {
                                reloadTrigger = UUID()
                            }

                            Menu("Service") {
                                Button("Boosteroid") { pad.currentURL = "https://boosteroid.com"; reloadTrigger = UUID() }
                                Button("Xbox Cloud") { pad.currentURL = "https://xbox.com"; reloadTrigger = UUID() }
                                Button("GeForce NOW") { pad.currentURL = "https://geforcenow.com"; reloadTrigger = UUID() }
                            }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.75))
                        .clipShape(Capsule())
                    }
                }
                .padding(.top, 8)

                if pad.showMenu {
                    HStack(spacing: 8) {
                        Text("R-Stick Speed: \(String(format: "%.1fx", pad.rightSensitivity))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white)
                        Slider(value: $pad.rightSensitivity, in: 0.3...2.0, step: 0.1)
                            .frame(width: 140)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.75))
                    .clipShape(Capsule())
                }

                Spacer()
            }
        }
    }
}

struct WebViewContainer: UIViewRepresentable {
    @ObservedObject var pad: VirtualGamepadState
    var reloadTrigger: UUID

    func makeCoordinator() -> Coordinator { Coordinator(pad: pad) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let js = """
        (function() {
            window.__iBoostPad = { b: new Array(17).fill(0), a: [0,0,0,0] };
            const virtualPad = {
                id: "Xbox Wireless Controller (STANDARD GAMEPAD Vendor: 045e Product: 02fd)",
                index: 0,
                connected: true,
                timestamp: performance.now(),
                mapping: "standard",
                get axes() { return window.__iBoostPad.a; },
                get buttons() {
                    return window.__iBoostPad.b.map(v => ({ pressed: v > 0.5, touched: v > 0, value: v }));
                }
            };
            const origGetGamepads = navigator.getGamepads ? navigator.getGamepads.bind(navigator) : () => [];
            navigator.getGamepads = function() {
                const real = origGetGamepads() || [];
                const list = [virtualPad];
                for (let i = 0; i < real.length; i++) {
                    if (real[i]) list.push(real[i]);
                }
                return list;
            };
        })();
        """
        let script = WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = .black
        context.coordinator.startSync(webView: webView)

        if let url = URL(string: pad.currentURL) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastReload != reloadTrigger {
            context.coordinator.lastReload = reloadTrigger
            if let url = URL(string: pad.currentURL) {
                webView.load(URLRequest(url: url))
            }
        }
    }

    class Coordinator {
        var pad: VirtualGamepadState
        var timer: Timer?
        var lastReload = UUID()

        init(pad: VirtualGamepadState) { self.pad = pad }

        func startSync(webView: WKWebView) {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self, weak webView] _ in
                guard let self = self, let webView = webView else { return }
                let payload = self.pad.jsonPayload()
                webView.evaluateJavaScript("if(window.__iBoostPad){window.__iBoostPad=\(payload);}", completionHandler: nil)
            }
        }
    }
}

struct MoonlightOverlayView: View {
    @ObservedObject var pad: VirtualGamepadState

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 75, y: 45)) {
                    MoonlightButton(label: "L2", width: 85, height: 42) { pad.buttons[6] = $0 }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 75, y: 98)) {
                    MoonlightButton(label: "L1", width: 85, height: 42) { pad.buttons[4] = $0 }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 75, y: 45)) {
                    MoonlightButton(label: "R2", width: 85, height: 42) { pad.buttons[7] = $0 }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 75, y: 98)) {
                    MoonlightButton(label: "R1", width: 85, height: 42) { pad.buttons[5] = $0 }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 105, y: h * 0.52)) {
                    ZStack {
                        MoonlightButton(label: "▲", width: 46, height: 46) { pad.buttons[12] = $0 }.offset(y: -46)
                        MoonlightButton(label: "▼", width: 46, height: 46) { pad.buttons[13] = $0 }.offset(y: 46)
                        MoonlightButton(label: "◀", width: 46, height: 46) { pad.buttons[14] = $0 }.offset(x: -46)
                        MoonlightButton(label: "▶", width: 46, height: 46) { pad.buttons[15] = $0 }.offset(x: 46)
                    }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 105, y: h * 0.52)) {
                    ZStack {
                        MoonlightButton(label: "Y", width: 48, height: 48, isCircle: true) { pad.buttons[3] = $0 }.offset(y: -48)
                        MoonlightButton(label: "A", width: 48, height: 48, isCircle: true) { pad.buttons[0] = $0 }.offset(y: 48)
