import Foundation
import RacingRender
import RacingCore
#if canImport(WinSDK)
import WinSDK
#endif

// Apex Formula - a Formula 1 style race game.
//
// Keyboard and mouse: WASD or arrow keys drive, C changes camera, Esc pauses,
// R restarts, M switches mouse steering, T shows the touch overlay.
// Touch: drag the pad on the left to steer, hold GAS or BRAKE on the right.

var gSession: GameSession?
var gRunning = true
var gKeys = Set<Int>()
var gMouseX: Double = 0
var gMouseY: Double = 0
var gLeftDown = false
var gStartRequested = false

#if canImport(WinSDK)
let windowWidth = 1280
let windowHeight = 720

func wide(_ s: String) -> [UInt16] {
    Array(s.utf16) + [0]
}

func windowProc(_ hwnd: HWND?, _ msg: UINT, _ wParam: WPARAM, _ lParam: LPARAM) -> LRESULT {
    switch msg {
    case UINT(WM_DESTROY):
        gRunning = false
        PostQuitMessage(0)
        return 0
    case UINT(WM_CLOSE):
        gRunning = false
        return 0
    case UINT(WM_ERASEBKGND):
        return 1
    case UINT(WM_KEYDOWN), UINT(WM_SYSKEYDOWN):
        gKeys.insert(Int(wParam))
        return 0
    case UINT(WM_KEYUP), UINT(WM_SYSKEYUP):
        gKeys.remove(Int(wParam))
        return 0
    case UINT(WM_MOUSEMOVE):
        let x = Double(Int32(bitPattern: UINT32(truncatingIfNeeded: lParam) & 0xFFFF))
        let y = Double(Int32(bitPattern: UINT32(truncatingIfNeeded: lParam) >> 16))
        gMouseX = x
        gMouseY = y
        return 0
    case UINT(WM_LBUTTONDOWN):
        gLeftDown = true
        gMouseX = Double(Int16(truncatingIfNeeded: lParam))
        gMouseY = Double(Int16(truncatingIfNeeded: wParam))
        return 0
    case UINT(WM_LBUTTONUP):
        gLeftDown = false
        return 0
    default:
        return DefWindowProcW(hwnd, msg, wParam, lParam)
    }
}

func setupWindow() -> HWND? {
    let hInstance = GetModuleHandleW(nil)
    var wc = WNDCLASSEXW()
    wc.cbSize = UINT(MemoryLayout<WNDCLASSEXW>.size)
    wc.style = UINT(CS_HREDRAW) | UINT(CS_VREDRAW) | UINT(CS_OWNDC)
    wc.lpfnWndProc = windowProc
    wc.hInstance = hInstance
    wc.hbrBackground = nil

    var cls = wide("ApexFormulaWindow")
    var title = wide("Apex Formula")
    cls.withUnsafeBufferPointer { cb in
        wc.lpszClassName = cb.baseAddress
        _ = RegisterClassExW(&wc)
    }

    var rect = RECT(left: 0, top: 0, right: Int32(windowWidth), bottom: Int32(windowHeight))
    let style = UINT(WS_OVERLAPPEDWINDOW) & ~UINT(WS_THICKFRAME) & ~UINT(WS_MAXIMIZEBOX)
    AdjustWindowRectEx(&rect, style, false, 0)

    return title.withUnsafeBufferPointer { tb in
        cls.withUnsafeBufferPointer { cb in
            CreateWindowExW(0, cb.baseAddress, tb.baseAddress, style,
                            80, 60,
                            rect.right - rect.left, rect.bottom - rect.top,
                            nil, nil, hInstance, nil)
        }
    }
}
#endif

// MARK: - start

func main() {
    #if canImport(WinSDK)
    guard let hwnd = setupWindow() else {
        print("could not create the window")
        exit(1)
    }
    ShowWindow(hwnd, Int32(SW_SHOW))
    UpdateWindow(hwnd)

    let session = GameSession()
    gSession = session
    let renderer = Renderer(width: windowWidth, height: windowHeight)
    let hdcWindow = GetDC(hwnd)
    var bmi = BITMAPINFO()
    bmi.bmiHeader.biSize = DWORD(MemoryLayout<BITMAPINFOHEADER>.size)
    bmi.bmiHeader.biWidth = Int32(windowWidth)
    bmi.bmiHeader.biHeight = -Int32(windowHeight)
    bmi.bmiHeader.biPlanes = 1
    bmi.bmiHeader.biBitCount = 32
    bmi.bmiHeader.biCompression = DWORD(BI_RGB)

    var last = Date().timeIntervalSinceReferenceDate
    var accumulator = 0.0
    var steer = 0.0

    while gRunning {
        var msg = MSG()
        while PeekMessageW(&msg, nil, 0, 0, UINT(PM_REMOVE)) {
            TranslateMessage(&msg)
            DispatchMessageW(&msg)
        }
        if !gRunning { break }

        // input -> driver input
        let touch = session.showTouch
        let left = gKeys.contains(0x41) || gKeys.contains(0x25)      // A, left
        let right = gKeys.contains(0x44) || gKeys.contains(0x27)     // D, right
        let up = gKeys.contains(0x57) || gKeys.contains(0x26)        // W, up
        let down = gKeys.contains(0x53) || gKeys.contains(0x28)      // S, down
        let space = gKeys.contains(0x20)

        var target = (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0)
        if session.mouseSteer {
            let centre = Double(windowWidth) / 2
            let dx = (gMouseX - centre) / (centre * 0.55)
            target = max(-1, min(1, dx))
        }

        var throttle = up ? 1.0 : 0.0
        var brake = down ? 1.0 : 0.0
        if touch {
            let padX = 40.0, padW = min(360.0, Double(windowWidth) / 3.0), padY = Double(windowHeight) - 120.0
            let bx = Double(windowWidth) - 2 * 84 - 40
            if gLeftDown && gMouseY > Double(windowHeight) - 160 {
                if gMouseX >= padX && gMouseX <= padX + padW && gMouseY >= padY {
                    target = max(-1, min(1, (gMouseX - (padX + padW / 2)) / (padW / 2 - 30)))
                } else if gMouseX >= bx - 10 && gMouseX <= bx + 84 && gMouseY >= padY {
                    brake = 1
                } else if gMouseX > bx + 94 && gMouseX <= bx + 94 + 84 && gMouseY >= padY {
                    throttle = 1
                }
            }
        }

        steer += (target - steer) * min(1.0, 0.016 * 9.0)

        if gKeys.contains(0x0D) {                       // Enter
            if session.phase == .menu || session.phase == .finished {
                session.startRace()
            }
            gKeys.remove(0x0D)
        }
        if gKeys.contains(0x1B) {                       // Esc
            if session.phase == .menu { gRunning = false }
            else { session.togglePause() }
            gKeys.remove(0x1B)
        }
        if gKeys.contains(0x43) { session.cameraMode = (session.cameraMode + 1) % 4; gKeys.remove(0x43) }
        if gKeys.contains(0x52) { session.startRace(); gKeys.remove(0x52) }        // R
        if gKeys.contains(0x4D) { session.mouseSteer.toggle(); gKeys.remove(0x4D) } // M
        if gKeys.contains(0x54) { session.showTouch.toggle(); gKeys.remove(0x54) }  // T
        if gStartRequested && (session.phase == .menu || session.phase == .finished) {
            session.startRace()
        }
        gStartRequested = false

        // fixed step simulation
        let now = Date().timeIntervalSinceReferenceDate
        var dt = now - last
        last = now
        if dt > 0.25 { dt = 0.25 }
        accumulator += dt
        let step = 1.0 / 120.0
        var guardCount = 0
        let input = DriverInput(throttle: throttle, brake: brake, steer: steer, handbrake: space)
        while accumulator >= step && guardCount < 8 {
            session.update(dt: step, input: input, paused: session.phase == .paused)
            accumulator -= step
            guardCount += 1
        }

        // draw
        if session.phase == .menu {
            renderer.clear()
        } else {
            session.render(renderer)
        }
        Hud.draw(renderer, session.hudState(), track: session.track)
        if gLeftDown && session.phase == .menu { session.startRace() }

        renderer.pixels.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                _ = SetDIBitsToDevice(hdcWindow, 0, 0, DWORD(windowWidth), DWORD(windowHeight),
                                      Int32(0), Int32(0), UINT(0), UINT(windowHeight),
                                      UnsafeRawPointer(base), &bmi, UINT(DIB_RGB_COLORS))
            }
        }
        Sleep(1)
    }

    ReleaseDC(hwnd, hdcWindow)
    #else
    print("This build needs Windows. Use 'swift run RacingSim' to check the track.")
    #endif
}

main()
