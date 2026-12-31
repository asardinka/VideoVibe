#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QtCore/qt_windows.h>
#include <cmath>

class QWindow;

namespace videovibe::WindowsFrame {

class Controller final : public QObject, public QAbstractNativeEventFilter {
public:
    explicit Controller(QWindow& window, QObject* parent = nullptr);
    ~Controller() override;
    bool nativeEventFilter(const QByteArray& type, void* message, qintptr* result) override;
private:
    void showSystemMenu(POINT position);
    int frameHit(POINT point) const;
    void setCaptionHover(int hit);
    QWindow& window_;
    HWND handle_;
    int hovered_ = HTNOWHERE, pressed_ = HTNOWHERE;
};

// Coordinates from WM_NCHITTEST are physical pixels. QML button widths are
// logical pixels, independent of the application's optional content zoom.
struct Geometry {
    int width;
    int height;
    double ratio;
    int captionHeight;
    int buttonWidth;
    int iconWidth;
    bool maximized;

    int hit(int x, int y) const {
        if (x < 0 || y < 0 || x >= width || y >= height) return HTNOWHERE;
        if (captionHeight <= 0) return HTCLIENT;
        if (!maximized) {
            const auto edge = static_cast<int>(std::ceil(5 * ratio));
            const bool left = x < edge, right = x >= width - edge;
            const bool top = y < edge, bottom = y >= height - edge;
            if (top) return left ? HTTOPLEFT : right ? HTTOPRIGHT : HTTOP;
            if (bottom) return left ? HTBOTTOMLEFT : right ? HTBOTTOMRIGHT : HTBOTTOM;
            if (left) return HTLEFT;
            if (right) return HTRIGHT;
        }
        if (y >= captionHeight * ratio || x < iconWidth * ratio) return HTCLIENT;
        const auto distance = width - x;
        if (distance > 3 * buttonWidth * ratio) return HTCAPTION;
        if (distance > 2 * buttonWidth * ratio) return HTMINBUTTON;
        return distance > buttonWidth * ratio ? HTMAXBUTTON : HTCLOSE;
    }
};

} // namespace videovibe::WindowsFrame
