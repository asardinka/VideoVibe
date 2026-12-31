#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QHash>
#include <QMap>
#include <QPainterPath>
#include <QPointF>
#include <QRectF>
#include <functional>
#include <optional>

namespace videovibe {

class BoardDocument {
public:
    struct Geometry {
        QRectF bounds;
        QPainterPath stroke;
        bool singlePoint = false;
    };

    void load(const QJsonObject& snapshot);
    void apply(const QJsonArray& ops, const std::function<void(const QJsonObject&)>& before = {});
    QJsonObject snapshot() const;
    const QList<QJsonObject>& elements() const { return ordered_; }
    const QMap<int, QJsonObject>& checkpoints() const { return checkpoints_; }
    QJsonObject element(qint64 id) const { return elements_.value(id); }
    const Geometry* geometry(qint64 id) const;
    quint64 paintRevision() const { return paintRevision_; }
    std::optional<QRectF> paintDamageSince(quint64 revision) const;
    qint64 hit(QPointF point, qreal tolerance) const;
    QRectF bounds() const;
    double nextLayer() const { return topLayer_ + 1; }
    bool canSnapshot() const { return known_; }
    // Same quadratic midpoints as the browser editor.
    static QPainterPath strokePath(const QJsonArray& points);
    static void appendCurve(QPainterPath& path, QPointF control, QPointF next);
    static QRectF elementBounds(const QJsonObject& element);
    static void translateElement(QJsonObject& element, QPointF delta);

private:
    void applyOp(const QJsonObject& op);
    void replace(QJsonObject element);
    void updateGeometry(qint64 id, const QJsonObject& element);
    void damage(const QRectF& rect);
    void reorder();
    QMap<qint64, QJsonObject> elements_;
    QHash<qint64, Geometry> geometry_;
    QMap<int, QJsonObject> checkpoints_;
    QList<QJsonObject> ordered_;
    double topLayer_ = 0;
    quint64 paintRevision_ = 0;
    QList<QRectF> paintDamage_;
    quint64 orderRevision_ = 0;
    bool known_ = true;
};

} // namespace videovibe
