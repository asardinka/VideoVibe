#pragma once

#include <QJSValue>
#include <QKeyEvent>
#include <QKeySequence>
#include <QObject>
#include <QRegularExpression>
#include <QSet>
#include <QVariantMap>
#include <bit>
#include <utility>

namespace videovibe::BoardKeys {

// Keep the editor's command dispatch independent of the user's bindings. The
// second value is the checkpoint scope that used to be selected by Shift.
using Command = std::pair<int, bool>;

inline const QMap<QString, Command>& commands() {
    static const auto values = [] {
        QMap<QString, Command> map{
            {"boardPen", {Qt::Key_Q, false}}, {"boardErase", {Qt::Key_W, false}},
            {"boardSelect", {Qt::Key_E, false}}, {"boardDelete", {Qt::Key_R, false}},
            {"boardFit", {Qt::Key_A, false}}, {"boardCircle", {Qt::Key_X, false}},
            {"boardSave", {Qt::Key_S, false}}, {"boardPan", {Qt::Key_Space, false}},
            {"boardPeople", {Qt::Key_U, false}}, {"boardTools", {Qt::Key_I, false}},
            {"boardChat", {Qt::Key_C, false}}, {"boardCheckpoints", {Qt::Key_T, false}},
        };
        for (int digit = 0; digit < 10; ++digit) {
            map.insert(QStringLiteral("boardPersonal%1").arg(digit), {Qt::Key_0 + digit, false});
            map.insert(QStringLiteral("boardShared%1").arg(digit), {Qt::Key_0 + digit, true});
        }
        return map;
    }();
    return values;
}

inline QVariantMap preset() {
    QVariantMap map;
    for (auto it = commands().cbegin(); it != commands().cend(); ++it) {
        const auto [key, shared] = it.value();
        const QKeyCombination combo(shared ? Qt::ShiftModifier : Qt::NoModifier, static_cast<Qt::Key>(key));
        map.insert(it.key(), QStringList{QKeySequence(combo).toString(QKeySequence::PortableText)});
    }
    return map;
}

// Migrate profiles that predate board shortcuts, without taking a key away
// from a call action. An explicitly saved empty board map stays empty.
inline void addDefaults(QVariantMap& bindings) {
    QSet<QString> claimed;
    for (auto it = bindings.cbegin(); it != bindings.cend(); ++it) {
        if (commands().contains(it.key())) return;
        for (const auto& value : it.value().toStringList()) claimed.insert(value);
    }
    const auto defaults = preset();
    for (auto it = defaults.cbegin(); it != defaults.cend(); ++it)
        if (!claimed.contains(it.value().toStringList().first())) bindings.insert(it.key(), it.value());
}

// QML records the same physical keys as the canvas, even when Shift produces
// punctuation or the user's input layout is Cyrillic.
inline int physicalKey(int key, quint32 scanCode) {
#ifdef Q_OS_WIN
    if (scanCode >= 0x02 && scanCode <= 0x0b) return "1234567890"[scanCode - 0x02];
    if (scanCode >= 0x10 && scanCode <= 0x1b) return "QWERTYUIOP[]"[scanCode - 0x10];
    if (scanCode >= 0x1e && scanCode <= 0x29) return "ASDFGHJKL;'\x60"[scanCode - 0x1e];
    if (scanCode >= 0x2c && scanCode <= 0x35) return "ZXCVBNM,./"[scanCode - 0x2c];
    if (scanCode == 0x0c) return Qt::Key_Minus;
    if (scanCode == 0x0d) return Qt::Key_Equal;
    if (scanCode == 0x2b) return Qt::Key_Backslash;
    if (key == Qt::Key_Backtab) return Qt::Key_Tab;
#else
    Q_UNUSED(scanCode)
#endif
    return key;
}

inline QString prefix(Qt::KeyboardModifiers modifiers) {
    QString result;
    if (modifiers.testFlag(Qt::MetaModifier)) result += "Meta+";
    if (modifiers.testFlag(Qt::ControlModifier)) result += "Ctrl+";
    if (modifiers.testFlag(Qt::AltModifier)) result += "Alt+";
    if (modifiers.testFlag(Qt::ShiftModifier)) result += "Shift+";
    return result;
}

inline bool isModifier(int key) {
    return key == Qt::Key_Shift || key == Qt::Key_Control || key == Qt::Key_Alt || key == Qt::Key_AltGr
        || key == Qt::Key_Meta || key == Qt::Key_Super_L || key == Qt::Key_Super_R;
}

inline QString mouse(int button, Qt::KeyboardModifiers modifiers) {
    // Mouse 1/2/3 are left, right, middle. Back and forward are 4/5.
    const auto mask = unsigned(button);
    if (!std::has_single_bit(mask) || mask > unsigned(Qt::MaxMouseButton)) return {};
    return prefix(modifiers) + QStringLiteral("Mouse%1").arg(std::countr_zero(mask) + 1);
}

inline QString sequence(int key, Qt::KeyboardModifiers modifiers, quint32 scanCode = 0) {
    const auto scan = scanCode & 0x1ff;
    if (isModifier(key)) {
        if (key == Qt::Key_Shift) return scan == 0x36 ? "ShiftRight" : "ShiftLeft";
        if (key == Qt::Key_Control) return scan == 0x11d ? "CtrlRight" : "CtrlLeft";
        if (key == Qt::Key_Alt || key == Qt::Key_AltGr)
            return key == Qt::Key_AltGr || scan == 0x138 ? "AltRight" : "AltLeft";
        return key == Qt::Key_Super_R || scan == 0x15c ? "MetaRight" : "MetaLeft";
    }
    if (!key || key == Qt::Key_unknown) {
        if (!scan) return {};
        return prefix(modifiers) + QStringLiteral("Scan%1").arg(scan);
    }
    if (scan == 0x56) return prefix(modifiers) + "IntlBackslash";
    if (modifiers.testFlag(Qt::ControlModifier) && !modifiers.testFlag(Qt::AltModifier)
        && (key == Qt::Key_A || key == Qt::Key_C || key == Qt::Key_V || key == Qt::Key_X
            || key == Qt::Key_Y || key == Qt::Key_Z)) return {};
    if (modifiers.testFlag(Qt::AltModifier) && key == Qt::Key_F4) return {};
    const auto allowed = modifiers & (Qt::ControlModifier | Qt::ShiftModifier | Qt::AltModifier
                                      | Qt::MetaModifier | Qt::KeypadModifier);
    return QKeySequence(QKeyCombination(allowed, static_cast<Qt::Key>(key))).toString(QKeySequence::PortableText);
}

inline bool customSequence(const QString& text) {
    static const QRegularExpression allowed(QStringLiteral(
        R"(^(?:(?:Shift|Ctrl|Alt|Meta)(?:Left|Right)|(?:Meta\+)?(?:Ctrl\+)?(?:Alt\+)?(?:Shift\+)?(?:Mouse(?:[1-9]|1\d|2[0-7])|Scan(?:[1-9]\d?|[1-4]\d\d|50\d|51[01])|IntlBackslash))$)"));
    return allowed.match(text).hasMatch();
}

inline QString actionFor(const QVariantMap& bindings, const QString& shortcut) {
    for (auto it = bindings.cbegin(); !shortcut.isEmpty() && it != bindings.cend(); ++it)
        if (it.value().toStringList().contains(shortcut)) return it.key();
    return {};
}

inline QVariantMap editorBindings(QObject* editor) {
    const auto property = editor->property("boardHotkeys");
    return property.metaType() == QMetaType::fromType<QJSValue>()
        ? property.value<QJSValue>().toVariant().toMap() : property.toMap();
}

inline Command match(QKeyEvent* event, QObject* editor) {
    const auto bindings = editorBindings(editor);
    const int key = physicalKey(event->key(), event->nativeScanCode());
    const QByteArray held = "_vvHeld_" + QByteArray::number(event->nativeScanCode() ? int(event->nativeScanCode()) : key)
        + (event->modifiers().testFlag(Qt::KeypadModifier) ? "_num" : "");
    // Key-up may arrive after a modifier was released. Never synthesize a
    // release for a key that was pressed outside this particular editor.
    if (event->type() == QEvent::KeyRelease || event->isAutoRepeat()) {
        const auto action = editor->property(held.constData()).toString();
        if (event->type() == QEvent::KeyRelease && !event->isAutoRepeat())
            editor->setProperty(held.constData(), {});
        return bindings.contains(action) ? commands().value(action) : Command{};
    }
    const auto shortcut = sequence(key, event->modifiers(), event->nativeScanCode());
    for (auto it = bindings.cbegin(); !shortcut.isEmpty() && it != bindings.cend(); ++it) {
        if (!it.value().toStringList().contains(shortcut)) continue;
        editor->setProperty(held.constData(), it.key());
        return commands().value(it.key());
    }
    editor->setProperty(held.constData(), {});
    return {};
}

}
