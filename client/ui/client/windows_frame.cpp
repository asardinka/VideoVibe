#include "windows_frame.h"

#include <QAction>
#include <QCoreApplication>
#include <QVariant>
#include <QWindow>

namespace videovibe::WindowsFrame {

Controller::Controller(QWindow& window, QObject* parent)
    : QObject(parent), window_(window), handle_(reinterpret_cast<HWND>(window.winId())) {
    if (!window_.property("useWindowsFrame").toBool()) return;
    // Keep the native resizable/maximizable window semantics used by Snap and
    // the taskbar. Only the title and border pixels belong to Qt Quick.
    const LONG_PTR style = GetWindowLongPtrW(handle_, GWL_STYLE);
    const auto flags = (style & ~static_cast<LONG_PTR>(WS_POPUP)) | WS_OVERLAPPEDWINDOW;
    QCoreApplication::instance()->installNativeEventFilter(this);
    SetWindowLongPtrW(handle_, GWL_STYLE, flags);
    SetWindowPos(handle_, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE |
                                              SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
    auto* menu = new QAction(this);
    connect(menu, &QAction::triggered, this, [this] {
        POINT at{0, static_cast<LONG>(std::round(window_.property("captionHeight").toReal() * window_.devicePixelRatio()))};
        ClientToScreen(handle_, &at);
        showSystemMenu(at);
    });
    window_.setProperty("windowMenuAction", QVariant::fromValue(static_cast<QObject*>(menu)));
}

void Controller::showSystemMenu(POINT position) {
    const auto menu = GetSystemMenu(handle_, FALSE);
    if (!menu) return;
    const bool zoomed = IsZoomed(handle_);
    const auto enable = [menu](UINT id, bool allowed) {
        EnableMenuItem(menu, id, MF_BYCOMMAND | (allowed ? MF_ENABLED : MF_GRAYED));
    };
    enable(SC_RESTORE, zoomed);
    enable(SC_MOVE, !zoomed);
    enable(SC_SIZE, !zoomed);
    enable(SC_MAXIMIZE, !zoomed);
    enable(SC_MINIMIZE, true);
    SetForegroundWindow(handle_);
    const auto command = TrackPopupMenuEx(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                          position.x, position.y, handle_, nullptr);
    if (command) PostMessageW(handle_, WM_SYSCOMMAND, command, 0);
}

int Controller::frameHit(POINT point) const {
    RECT rect{};
    if (!GetClientRect(handle_, &rect) || !ScreenToClient(handle_, &point)) return HTCLIENT;
    const Geometry geometry{
        static_cast<int>(rect.right), static_cast<int>(rect.bottom), window_.devicePixelRatio(),
        window_.property("captionHeight").toInt(), window_.property("captionButtonWidth").toInt(),
        window_.property("captionIconWidth").toInt(), IsZoomed(handle_) != FALSE};
    return geometry.hit(point.x, point.y);
}

static bool isCaptionButton(int hit) {
    return hit == HTMINBUTTON || hit == HTMAXBUTTON || hit == HTCLOSE;
}

void Controller::setCaptionHover(int hit) {
    if (!isCaptionButton(hit)) hit = HTNOWHERE;
    if (hovered_ == hit) return;
    hovered_ = hit;
    const auto button = hit == HTMINBUTTON ? QStringLiteral("minimize")
        : hit == HTMAXBUTTON ? QStringLiteral("maximize")
        : hit == HTCLOSE ? QStringLiteral("close") : QString{};
    window_.setProperty("captionHover", button);
    if (hit != HTNOWHERE) {
        TRACKMOUSEEVENT tracking{sizeof(TRACKMOUSEEVENT), TME_NONCLIENT | TME_LEAVE, handle_, 0};
        TrackMouseEvent(&tracking);
    }
}

Controller::~Controller() {
    if (auto* app = QCoreApplication::instance()) app->removeNativeEventFilter(this);
}

bool Controller::nativeEventFilter(const QByteArray& type, void* raw, qintptr* result) {
    if (type != "windows_generic_MSG" && type != "windows_dispatcher_MSG") return false;
    const auto& message = *static_cast<const MSG*>(raw);
    if (message.hwnd != handle_) return false;
    // Qt can deliver a queued non-client click with a null result pointer.
    // Only messages that have to return a hit-test code need that pointer.
    const auto handled = [result](qintptr value = 0) {
        if (result) *result = value;
        return true;
    };
    if (message.message == WM_NCCALCSIZE) {
        if (message.wParam && IsZoomed(handle_) && window_.visibility() != QWindow::FullScreen) {
            auto& target = reinterpret_cast<NCCALCSIZE_PARAMS*>(message.lParam)->rgrc[0];
            MONITORINFO info{sizeof(MONITORINFO)};
            if (GetMonitorInfoW(MonitorFromRect(&target, MONITOR_DEFAULTTONEAREST), &info))
                target = info.rcWork;
        }
        return handled();
    }
    if (window_.visibility() == QWindow::FullScreen) return false;
    const POINT screen{static_cast<short>(LOWORD(message.lParam)), static_cast<short>(HIWORD(message.lParam))};
    switch (message.message) {
    case WM_NCHITTEST:
        return result && handled(frameHit(screen));
    case WM_NCMOUSEMOVE:
        setCaptionHover(static_cast<int>(message.wParam));
        // Default non-client hover also offers Windows 11 Snap layouts.
        return false;
    case WM_MOUSEMOVE:
        if (pressed_ != HTNOWHERE) {
            auto point = screen;
            ClientToScreen(handle_, &point);
            setCaptionHover(frameHit(point) == pressed_ ? pressed_ : HTNOWHERE);
        } else setCaptionHover(HTNOWHERE);
        break;
    case WM_NCMOUSELEAVE:
        setCaptionHover(HTNOWHERE);
        break;
    case WM_NCLBUTTONDOWN:
    case WM_NCLBUTTONDBLCLK:
        // Handle all three buttons outside the Qt Quick overlay. A modal
        // board or picker otherwise absorbs clicks in the window header.
        if (isCaptionButton(static_cast<int>(message.wParam))) {
            SetCapture(handle_);
            if (GetCapture() != handle_) return false;
            pressed_ = static_cast<int>(message.wParam);
            setCaptionHover(pressed_);
            return handled();
        }
        break;
    case WM_CAPTURECHANGED:
    case WM_CANCELMODE: {
        const bool release = pressed_ != HTNOWHERE && message.message == WM_CANCELMODE && GetCapture() == handle_;
        pressed_ = HTNOWHERE;
        if (release) ReleaseCapture();
        setCaptionHover(HTNOWHERE);
        break;
    }
    case WM_NCLBUTTONUP:
    case WM_LBUTTONUP:
        if (pressed_ != HTNOWHERE) {
            auto point = screen;
            if (message.message == WM_LBUTTONUP) ClientToScreen(handle_, &point);
            const int button = pressed_;
            pressed_ = HTNOWHERE;
            if (GetCapture() == handle_) ReleaseCapture();
            if (frameHit(point) == button) {
                const auto command = button == HTCLOSE ? SC_CLOSE : button == HTMINBUTTON ? SC_MINIMIZE
                    : IsZoomed(handle_) ? SC_RESTORE : SC_MAXIMIZE;
                PostMessageW(handle_, WM_SYSCOMMAND, command, 0);
            }
            return handled();
        }
        break;
    case WM_NCRBUTTONUP:
        if (message.wParam == HTCAPTION) {
            showSystemMenu(screen);
            return handled();
        }
        break;
    case WM_SYSCOMMAND:
        if ((message.wParam & 0xfff0) == SC_KEYMENU && message.lParam == VK_SPACE) {
            POINT at{0, static_cast<LONG>(std::round(window_.property("captionHeight").toReal() * window_.devicePixelRatio()))};
            ClientToScreen(handle_, &at);
            showSystemMenu(at);
            return handled();
        }
        break;
    }
    return false;
}

} // namespace videovibe::WindowsFrame
