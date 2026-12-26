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
    static var orientationLock: UIInterfaceOrientationMask = .allButUpsideDown

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return AppDelegate.orientationLock
    }

    func applicationDidFinishLaunching(_ application: UIApplication) {
        UIApplication.shared.isIdleTimerDisabled = true
    }
}

enum OrientationMode: String, CaseIterable {
    case auto = "Auto-Rotate"
    case landscape = "Landscape"
    case portrait = "Portrait"
}

enum InputMode: String, CaseIterable {
    case gamepad = "Gamepad"
    case keyboardMouse = "Keyboard + Mouse"
}

final class VirtualGamepadState: ObservableObject {
    @Published var showControls = true
    @Published var editLayout = false
    @Published var showMenu = false
    @Published var rightSensitivity: Double = 1.0
    @Published var mouseSensitivity: Double = 1.5
    @Published var currentURL: String = "https://boosteroid.com"
    @Published var orientationMode: OrientationMode = .auto
    @Published var inputMode: InputMode = .gamepad

    var buttons = Array(repeating: false, count: 17)
    var axes = Array(repeating: 0.0, count: 4)

    func setBtn(_ idx: Int, _ val: Bool) {
        if idx >= 0 && idx < buttons.count { buttons[idx] = val }
    }

    func setAxis(_ idx: Int, _ val: Double) {
        if idx >= 0 && idx < axes.count { axes[idx] = val }
    }

    func applyOrientation(_ mode: OrientationMode) {
        orientationMode = mode
        switch mode {
        case .auto:
            AppDelegate.orientationLock = .allButUpsideDown
        case .landscape:
            AppDelegate.orientationLock = .landscape
        case .portrait:
            AppDelegate.orientationLock = .portrait
        }
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            if #available(iOS 16.0, *) {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: AppDelegate.orientationLock))
            }
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }

    func jsonPayload() -> String {
        let btnStr = buttons.map { $0 ? "1" : "0" }.joined(separator: ",")
        let axStr = axes.map { String(format: "%.4f", $0) }.joined(separator: ",")
        return "{\"b\":[\(btnStr)],\"a\":[\(axStr)]}"
    }
}

struct ContentView: View {
    @StateObject private var pad = VirtualGamepadState()
    @State private var reloadTrigger = UUID()
    @State private var jsCommand: String? = nil

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebViewContainer(pad: pad, reloadTrigger: reloadTrigger, jsCommand: $jsCommand)
                .ignoresSafeArea()

            if pad.showControls {
                if pad.inputMode == .gamepad {
                    MoonlightOverlayView(pad: pad)
                        .ignoresSafeArea()
                } else {
                    KeyboardMouseOverlayView(pad: pad) { cmd in
                        jsCommand = cmd
                    }
                    .ignoresSafeArea()
                }
            }

            VStack {
                HStack(spacing: 8) {
                    Button(action: { withAnimation { pad.showMenu.toggle() } }) {
                        Image(systemName: pad.showMenu ? "xmark.circle.fill" : "gamecontroller.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.45))
                            .clipShape(Capsule())
                    }

                    if pad.showMenu {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button(pad.showControls ? "Hide Pad" : "Show Pad") {
                                    pad.showControls.toggle()
                                }

                                Button(pad.inputMode == .gamepad ? "Mode: Pad" : "Mode: K+M") {
                                    pad.inputMode = (pad.inputMode == .gamepad) ? .keyboardMouse : .gamepad
                                }
                                .foregroundColor(.cyan)

                                Menu("Rotate: \(pad.orientationMode.rawValue)") {
                                    ForEach(OrientationMode.allCases, id: \.self) { mode in
                                        Button(mode.rawValue) { pad.applyOrientation(mode) }
                                    }
                                }

                                if pad.inputMode == .gamepad {
                                    Button(pad.editLayout ? "Done Edit" : "Move Btns") {
                                        pad.editLayout.toggle()
                                    }
                                    .foregroundColor(pad.editLayout ? .yellow : .white)
                                }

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
                        }
                        .background(Color.black.opacity(0.75))
                        .clipShape(Capsule())
                    }
                }
                .padding(.top, 8)
                .padding(.horizontal, 8)

                if pad.showMenu {
                    HStack(spacing: 8) {
                        if pad.inputMode == .gamepad {
                            Text("R-Stick: \(String(format: "%.1fx", pad.rightSensitivity))")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white)
                            Slider(value: $pad.rightSensitivity, in: 0.3...2.0, step: 0.1)
                                .frame(width: 130)
                        } else {
                            Text("Mouse Speed: \(String(format: "%.1fx", pad.mouseSensitivity))")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white)
                            Slider(value: $pad.mouseSensitivity, in: 0.5...3.0, step: 0.1)
                                .frame(width: 130)
                        }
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
    @Binding var jsCommand: String?

    func makeCoordinator() -> Coordinator { Coordinator(pad: pad) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let js = """
        (function() {
            Object.defineProperty(navigator, 'platform', { get: () => 'MacIntel' });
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

            window.__iBoostMouse = { x: window.innerWidth / 2, y: window.innerHeight / 2 };
            window.__iBoostMoveMouse = function(dx, dy) {
                window.__iBoostMouse.x = Math.max(0, Math.min(window.innerWidth, window.__iBoostMouse.x + dx));
                window.__iBoostMouse.y = Math.max(0, Math.min(window.innerHeight, window.__iBoostMouse.y + dy));
                const el = document.elementFromPoint(window.__iBoostMouse.x, window.__iBoostMouse.y) || document.body;
                el.dispatchEvent(new MouseEvent('mousemove', {
                    bubbles: true, cancelable: true, view: window,
                    clientX: window.__iBoostMouse.x, clientY: window.__iBoostMouse.y,
                    movementX: dx, movementY: dy
                }));
            };
            window.__iBoostMouseBtn = function(btn, down) {
                const el = document.elementFromPoint(window.__iBoostMouse.x, window.__iBoostMouse.y) || document.body;
                const type = down ? 'mousedown' : 'mouseup';
                el.dispatchEvent(new MouseEvent(type, {
                    bubbles: true, cancelable: true, view: window,
                    button: btn, buttons: down ? (btn === 2 ? 2 : 1) : 0,
                    clientX: window.__iBoostMouse.x, clientY: window.__iBoostMouse.y
                }));
                if (!down && btn === 0) {
                    el.dispatchEvent(new MouseEvent('click', {
                        bubbles: true, cancelable: true, view: window,
                        button: 0, clientX: window.__iBoostMouse.x, clientY: window.__iBoostMouse.y
                    }));
                }
            };
            window.__iBoostKey = function(key, code, keyCode, down) {
                const target = document.activeElement || document.body;
                target.dispatchEvent(new KeyboardEvent(down ? 'keydown' : 'keyup', {
                    key: key, code: code, keyCode: keyCode, which: keyCode,
                    bubbles: true, cancelable: true
                }));
            };
        })();
        """
        let script = WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        config.userContentController.addUserScript(script)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = context.coordinator
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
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
        if let cmd = jsCommand {
            webView.evaluateJavaScript(cmd, completionHandler: nil)
            DispatchQueue.main.async { self.jsCommand = nil }
        }
    }

    class Coordinator: NSObject, WKUIDelegate {
        var pad: VirtualGamepadState
        var timer: Timer?
        var lastReload = UUID()

        init(pad: VirtualGamepadState) { self.pad = pad }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func startSync(webView: WKWebView) {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self, weak webView] _ in
                guard let self = self, let webView = webView else { return }
                let payload = self.pad.jsonPayload()
                webView.evaluateJavaScript("if(window.__iBoostPad){window.__iBoostPad=\(payload);}", completionHandler: nil)
            }
        }
    }
}

struct KeyboardMouseOverlayView: View {
    @ObservedObject var pad: VirtualGamepadState
    let sendJS: (String) -> Void
    @State private var lastTrackLoc: CGPoint? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Right-half Laptop Trackpad Area for Mouse Aim/Look
                Rectangle()
                    .fill(Color.white.opacity(0.02))
                    .frame(width: w * 0.55, height: h * 0.72)
                    .position(x: w * 0.72, y: h * 0.48)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                if let prev = lastTrackLoc {
                                    let dx = (val.location.x - prev.x) * pad.mouseSensitivity
                                    let dy = (val.location.y - prev.y) * pad.mouseSensitivity
                                    sendJS("window.__iBoostMoveMouse && window.__iBoostMoveMouse(\(dx), \(dy));")
                                }
                                lastTrackLoc = val.location
                            }
                            .onEnded { _ in lastTrackLoc = nil }
                    )

                // Left-side WASD Cluster
                ZStack {
                    MoonlightButton(label: "W", width: 46, height: 46, fontSize: 16, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('w','KeyW',87,\($0));")
                    }.offset(y: -48)
                    MoonlightButton(label: "S", width: 46, height: 46, fontSize: 16, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('s','KeyS',83,\($0));")
                    }.offset(y: 48)
                    MoonlightButton(label: "A", width: 46, height: 46, fontSize: 16, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('a','KeyA',65,\($0));")
                    }.offset(x: -48)
                    MoonlightButton(label: "D", width: 46, height: 46, fontSize: 16, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('d','KeyD',68,\($0));")
                    }.offset(x: 48)
                }
                .position(x: 110, y: h * 0.58)

                // Mouse Left Click / Right Click Buttons
                HStack(spacing: 12) {
                    MoonlightButton(label: "LMB", width: 64, height: 42, fontSize: 13, hasBox: true) {
                        sendJS("window.__iBoostMouseBtn && window.__iBoostMouseBtn(0,\($0));")
                    }
                    MoonlightButton(label: "RMB", width: 64, height: 42, fontSize: 13, hasBox: true) {
                        sendJS("window.__iBoostMouseBtn && window.__iBoostMouseBtn(2,\($0));")
                    }
                }
                .position(x: w - 105, y: h - 90)

                // Bottom Utility Keys (ESC, SHIFT, CTRL, SPACE, E, R)
                HStack(spacing: 8) {
                    MoonlightButton(label: "ESC", width: 48, height: 32, fontSize: 11, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('Escape','Escape',27,\($0));")
                    }
                    MoonlightButton(label: "SHIFT", width: 54, height: 32, fontSize: 11, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('Shift','ShiftLeft',16,\($0));")
                    }
                    MoonlightButton(label: "SPACE", width: 84, height: 32, fontSize: 11, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey(' ','Space',32,\($0));")
                    }
                    MoonlightButton(label: "E", width: 38, height: 32, fontSize: 12, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('e','KeyE',69,\($0));")
                    }
                    MoonlightButton(label: "R", width: 38, height: 32, fontSize: 12, hasBox: true) {
                        sendJS("window.__iBoostKey && window.__iBoostKey('r','KeyR',82,\($0));")
                    }
                }
                .position(x: w * 0.5, y: h - 32)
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
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 105, y: 42)) {
                    MoonlightButton(label: "L2", width: 70, height: 42, fontSize: 20) { pad.setBtn(6, $0) }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 115, y: 108)) {
                    MoonlightButton(label: "L1", width: 70, height: 42, fontSize: 20) { pad.setBtn(4, $0) }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 115, y: 42)) {
                    MoonlightButton(label: "R2", width: 70, height: 42, fontSize: 20) { pad.setBtn(7, $0) }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 125, y: 108)) {
                    MoonlightButton(label: "R1", width: 70, height: 42, fontSize: 20) { pad.setBtn(5, $0) }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 105, y: h * 0.56)) {
                    ZStack {
                        MoonlightButton(label: "▲", width: 48, height: 48, fontSize: 18) { pad.setBtn(12, $0) }.offset(y: -44)
                        MoonlightButton(label: "▼", width: 48, height: 48, fontSize: 18) { pad.setBtn(13, $0) }.offset(y: 44)
                        MoonlightButton(label: "◀", width: 48, height: 48, fontSize: 18) { pad.setBtn(14, $0) }.offset(x: -44)
                        MoonlightButton(label: "▶", width: 48, height: 48, fontSize: 18) { pad.setBtn(15, $0) }.offset(x: 44)
                    }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 110, y: h * 0.55)) {
                    ZStack {
                        MoonlightButton(label: "Y", width: 50, height: 50, fontSize: 20) { pad.setBtn(3, $0) }.offset(y: -46)
                        MoonlightButton(label: "A", width: 50, height: 50, fontSize: 20) { pad.setBtn(0, $0) }.offset(y: 46)
                        MoonlightButton(label: "X", width: 50, height: 50, fontSize: 20) { pad.setBtn(2, $0) }.offset(x: -46)
                        MoonlightButton(label: "B", width: 50, height: 50, fontSize: 20) { pad.setBtn(1, $0) }.offset(x: 46)
                    }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w * 0.31, y: h * 0.76)) {
                    MoonlightStick(size: 112) { x, y in
                        pad.setAxis(0, x)
                        pad.setAxis(1, y)
                    }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w * 0.67, y: h * 0.76)) {
                    MoonlightStick(size: 112) { x, y in
                        pad.setAxis(2, max(-1, min(1, x * pad.rightSensitivity)))
                        pad.setAxis(3, max(-1, min(1, y * pad.rightSensitivity)))
                    }
                }

                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 115, y: h - 34)) {
                    MoonlightButton(label: "SELECT", width: 72, height: 28, fontSize: 10, hasBox: true) { pad.setBtn(8, $0) }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: 205, y: h - 34)) {
                    MoonlightButton(label: "L3", width: 42, height: 28, fontSize: 11, hasBox: true) { pad.setBtn(10, $0) }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 205, y: h - 34)) {
                    MoonlightButton(label: "R3", width: 42, height: 28, fontSize: 11, hasBox: true) { pad.setBtn(11, $0) }
                }
                DraggableControl(editMode: pad.editLayout, defaultPos: CGPoint(x: w - 115, y: h - 34)) {
                    MoonlightButton(label: "START", width: 72, height: 28, fontSize: 10, hasBox: true) { pad.setBtn(9, $0) }
                }
            }
        }
    }
}

struct DraggableControl<Content: View>: View {
    var editMode: Bool
    var defaultPos: CGPoint
    @ViewBuilder var content: () -> Content
    @State private var offset: CGSize = .zero
    @State private var lastDrag: CGSize = .zero

    var body: some View {
        content()
            .overlay(editMode ? RoundedRectangle(cornerRadius: 8).stroke(Color.yellow, lineWidth: 1.5) : nil)
            .position(x: defaultPos.x + offset.width, y: defaultPos.y + offset.height)
            .gesture(
                editMode ? DragGesture()
                    .onChanged { val in
                        offset = CGSize(width: lastDrag.width + val.translation.width, height: lastDrag.height + val.translation.height)
                    }
                    .onEnded { _ in lastDrag = offset }
                : nil
            )
    }
}

struct MoonlightButton: View {
    let label: String
    let width: CGFloat
    let height: CGFloat
    var fontSize: CGFloat = 16
    var hasBox: Bool = false
    let onStateChange: (Bool) -> Void
    @State private var isPressed = false

    var body: some View {
        Text(label)
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .foregroundColor(isPressed ? .white : .white.opacity(0.85))
            .shadow(color: .black.opacity(0.75), radius: 2, x: 0, y: 1)
            .frame(width: width, height: height)
            .background(hasBox ? Color.black.opacity(isPressed ? 0.55 : 0.30) : Color.white.opacity(isPressed ? 0.18 : 0.001))
            .overlay(
                hasBox
                    ? AnyView(Rectangle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    : AnyView(EmptyView())
            )
            .scaleEffect(isPressed ? 1.12 : 1.0)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed { isPressed = true; onStateChange(true) }
                    }
                    .onEnded { _ in
                        isPressed = false; onStateChange(false)
                    }
            )
    }
}

struct MoonlightStick: View {
    let size: CGFloat
    let onMove: (Double, Double) -> Void

    var body: some View {
        MoonlightStickRepresentable(size: size, onMove: onMove)
            .frame(width: size, height: size)
    }
}

struct MoonlightStickRepresentable: UIViewRepresentable {
    let size: CGFloat
    let onMove: (Double, Double) -> Void

    func makeUIView(context: Context) -> ThumbstickUIView {
        let view = ThumbstickUIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
        view.onMove = onMove
        return view
    }

    func updateUIView(_ uiView: ThumbstickUIView, context: Context) {}

    class ThumbstickUIView: UIView {
        var onMove: ((Double, Double) -> Void)?
        private var trackedTouch: UITouch?
        private let knobView = UIView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            backgroundColor = UIColor.white.withAlphaComponent(0.16)
            layer.cornerRadius = frame.width / 2

            let dotSize: CGFloat = 5
            let dotOffset: CGFloat = frame.width * 0.36
            let center = CGPoint(x: frame.width / 2, y: frame.height / 2)
            let offsets: [(CGFloat, CGFloat)] = [(0, -dotOffset), (0, dotOffset), (-dotOffset, 0), (dotOffset, 0)]
            for (ox, oy) in offsets {
                let dot = UIView(frame: CGRect(x: 0, y: 0, width: dotSize, height: dotSize))
                dot.center = CGPoint(x: center.x + ox, y: center.y + oy)
                dot.backgroundColor = UIColor.white.withAlphaComponent(0.85)
                dot.layer.cornerRadius = dotSize / 2
                dot.isUserInteractionEnabled = false
                addSubview(dot)
            }

            let knobSize: CGFloat = frame.width * 0.44
            knobView.frame = CGRect(x: (frame.width - knobSize)/2, y: (frame.height - knobSize)/2, width: knobSize, height: knobSize)
            knobView.backgroundColor = UIColor.white.withAlphaComponent(0.92)
            knobView.layer.cornerRadius = knobSize / 2
            knobView.isUserInteractionEnabled = false
            addSubview(knobView)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            if trackedTouch == nil, let touch = touches.first {
                trackedTouch = touch
                updateStick(with: touch)
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let tracked = trackedTouch, touches.contains(tracked) {
                updateStick(with: tracked)
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let tracked = trackedTouch, touches.contains(tracked) { resetStick() }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let tracked = trackedTouch, touches.contains(tracked) { resetStick() }
        }

        private func updateStick(with touch: UITouch) {
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let loc = touch.location(in: self)
            let maxRadius = (bounds.width - knobView.bounds.width) / 2
            var dx = loc.x - center.x
            var dy = loc.y - center.y
            let dist = hypot(dx, dy)
            if dist > maxRadius {
                dx = (dx / dist) * maxRadius
                dy = (dy / dist) * maxRadius
            }
            knobView.center = CGPoint(x: center.x + dx, y: center.y + dy)
            onMove?(Double(dx / maxRadius), Double(dy / maxRadius))
        }

        private func resetStick() {
            trackedTouch = nil
            knobView.center = CGPoint(x: bounds.midX, y: bounds.midY)
            onMove?(0.0, 0.0)
        }
    }
}