#include "board_document.h"
#include <QLineF>
#include <QTransform>
#include <algorithm>
#include <cmath>

namespace videovibe {
namespace {

constexpr auto invalidId = qint64{-1};
constexpr auto maxId = qint64{9007199254740991};

qint64 elementId(const QJsonValue& value) {
    const auto id = value.toInteger(invalidId);
    return id >= 0 && id <= maxId ? id : invalidId;
}

QPointF center(const QJsonObject& row) {
    return {row.value("cx").toDouble(), row.value("cy").toDouble()};
}

bool validNumber(const QJsonValue& value) {
    return value.isDouble() && std::isfinite(value.toDouble());
}

bool validCheckpoint(const QJsonObject& value) {
    const auto n = value.value("n").toInt(-1);
    return n >= 0 && n <= 9 && validNumber(value.value("x")) && validNumber(value.value("y")) &&
        std::abs(value.value("x").toDouble()) <= 8000000 && std::abs(value.value("y").toDouble()) <= 8000000;
}

qreal segmentDistance(QPointF point, QPointF a, QPointF b) {
    const auto edge = b - a;
    const auto square = QPointF::dotProduct(edge, edge);
    const auto t = square > 0 ? std::clamp(QPointF::dotProduct(point - a, edge) / square, 0.0, 1.0) : 0.0;
    return QLineF(point, a + t * edge).length();
}

void transform(QJsonObject& element, QPointF pivot, double sx, double sy, double angle, bool rotateFirst) {
    const auto sine = std::sin(angle), cosine = std::cos(angle);
    const auto map = [&](QPointF point) -> QPointF {
        point -= pivot;
        if (!rotateFirst) point = {point.x() * sx, point.y() * sy};
        const QPointF rotated{point.x() * cosine - point.y() * sine, point.x() * sine + point.y() * cosine};
        return pivot + (rotateFirst ? QPointF{rotated.x() * sx, rotated.y() * sy} : rotated);
    };
    if (element.value("k") == "s") {
        auto points = element.value("pts").toArray();
        for (qsizetype i = 0; i + 1 < points.size(); i += 2) {
            const auto mapped = map({points.at(i).toDouble(), points.at(i + 1).toDouble()});
            points[i] = mapped.x();
            points[i + 1] = mapped.y();
        }
        element.insert("pts", points);
        element.insert("w", element.value("w").toDouble() * std::sqrt(std::abs(sx * sy)));
    } else {
        const auto mapped = map(center(element));
        element.insert("cx", mapped.x());
        element.insert("cy", mapped.y());
        element.insert("hw", element.value("hw").toDouble() * std::abs(sx));
        element.insert("hh", element.value("hh").toDouble() * std::abs(sy));
        element.insert("a", element.value("a").toDouble() + angle);
    }
}

} // namespace

void BoardDocument::replace(QJsonObject element) {
    const auto id = elementId(element.value("id"));
    const auto kind = element.value("k").toString();
    if (id == invalidId || (kind != "s" && kind != "i")) {
        known_ = false;
        return;
    }
    if (kind == "s") {
        const auto points = element.value("pts").toArray();
        if (points.size() < 2 || points.size() % 2 || !validNumber(element.value("w"))
            || std::any_of(points.begin(), points.end(), [](const QJsonValue& p) { return !validNumber(p); })) {
            known_ = false;
            return;
        }
    } else if (element.value("url").toString().isEmpty()) {
        known_ = false;
        return;
    }
    auto layer = element.value("z").toDouble();
    if (layer == 0) {
        layer = nextLayer();
        element.insert("z", layer);
    }
    topLayer_ = std::max(topLayer_, layer);
    updateGeometry(id, element);
    elements_.insert(id, element);
    ++orderRevision_;
}

void BoardDocument::load(const QJsonObject& snapshot) {
    elements_.clear();
    geometry_.clear();
    ++paintRevision_;
    paintDamage_.clear();
    checkpoints_.clear();
    topLayer_ = 0;
    known_ = true;
    for (const auto& value : snapshot.value("els").toArray()) replace(value.toObject());
    if (snapshot.value("cpts").isArray()) {
        for (const auto& value : snapshot.value("cpts").toArray()) {
            const auto entry = value.toObject();
            if (validCheckpoint(entry))
                checkpoints_.insert(entry.value("n").toInt(), entry);
        }
    } else {
        const auto old = snapshot.value("cps").toArray();
        for (qsizetype i = 0; i + 2 < old.size(); i += 3) {
            const QJsonObject mark{{"n", old.at(i)}, {"x", old.at(i + 1)}, {"y", old.at(i + 2)}};
            if (validCheckpoint(mark)) checkpoints_.insert(old.at(i).toInt(), mark);
        }
    }
    reorder();
}

void BoardDocument::apply(const QJsonArray& ops, const std::function<void(const QJsonObject&)>& before) {
    // A remote pen normally adds one new element on the top layer. Keep the
    // stable z/id order without re-sorting the complete document for every stroke.
    if (ops.size() == 1) {
        const auto op = ops.first().toObject();
        const auto additions = op.value("els").toArray();
        if (op.value("t") == "add" && additions.size() == 1) {
            const auto element = additions.first().toObject();
            const auto id = elementId(element.value("id"));
            const auto z = element.value("z").toDouble();
            if (id >= 0 && !elements_.contains(id) && (z == 0 || z > topLayer_)) {
                if (before) before(op);
                replace(element);
                if (elements_.contains(id)) ordered_.append(elements_.value(id));
                return;
            }
        }
    }
    const auto previousOrder = orderRevision_;
    const auto previousPaint = paintRevision_;
    for (const auto& value : ops) {
        const auto op = value.toObject();
        if (before) before(op);
        applyOp(op);
    }
    if (previousOrder != orderRevision_) reorder();
    else if (previousPaint != paintRevision_) {
        // Moving and transforming elements preserves their z-order.
        for (auto& element : ordered_) element = elements_.value(elementId(element.value("id")));
    }
}

void BoardDocument::applyOp(const QJsonObject& op) {
    const auto type = op.value("t").toString();
    if (type == "add") {
        for (const auto& value : op.value("els").toArray()) replace(value.toObject());
    } else if (type == "cp") {
        if (validCheckpoint(op)) {
            auto checkpoint = op;
            checkpoint.remove("t");
            checkpoints_.insert(op.value("n").toInt(), checkpoint);
        }
    } else if (type == "cpx") {
        checkpoints_.remove(op.value("n").toInt(-1));
    } else if (type == "del" || type == "mov" || type == "xf" || type == "xf2") {
        const auto ids = op.value("ids").toArray();
        for (const auto& value : ids) {
            const auto id = elementId(value);
            auto found = elements_.find(id);
            if (found == elements_.end()) continue;
            if (type == "del") {
                elements_.erase(found);
                if (const auto* cached = geometry(id)) damage(cached->bounds);
                geometry_.remove(id);
                ++orderRevision_;
                continue;
            }
            if (type == "mov") {
                const QPointF delta{op.value("dx").toDouble(), op.value("dy").toDouble()};
                translateElement(*found, delta);
            } else transform(*found, {op.value("px").toDouble(), op.value("py").toDouble()},
                             op.value("sx").toDouble(1), op.value("sy").toDouble(1), op.value("a").toDouble(), type == "xf2");
            updateGeometry(id, *found);
        }
    } else {
        known_ = false;
    }
}

const BoardDocument::Geometry* BoardDocument::geometry(qint64 id) const {
    const auto it = geometry_.constFind(id);
    return it == geometry_.cend() ? nullptr : &it.value();
}

void BoardDocument::damage(const QRectF& rect) {
    ++paintRevision_;
    paintDamage_.append(rect);
    if (paintDamage_.size() > 128) paintDamage_.removeFirst();
}

std::optional<QRectF> BoardDocument::paintDamageSince(quint64 revision) const {
    if (revision > paintRevision_ || paintRevision_ - revision > quint64(paintDamage_.size())) return std::nullopt;
    QRectF affected;
    const auto start = paintDamage_.size() - qsizetype(paintRevision_ - revision);
    for (qsizetype index = start; index < paintDamage_.size(); ++index) affected = affected.united(paintDamage_[index]);
    return affected;
}

void BoardDocument::appendCurve(QPainterPath& path, QPointF control, QPointF next) {
    path.quadTo(control, (control + next) / 2);
}

QPainterPath BoardDocument::strokePath(const QJsonArray& points) {
    if (points.size() < 2) return {};
    QPainterPath path({points.at(0).toDouble(), points.at(1).toDouble()});
    QPointF last;
    for (qsizetype i = 2; i + 1 < points.size(); i += 2) {
        const QPointF next(points.at(i).toDouble(), points.at(i + 1).toDouble());
        if (i > 2) appendCurve(path, last, next);
        last = next;
    }
    if (points.size() >= 4) path.lineTo(last);
    return path;
}

void BoardDocument::updateGeometry(qint64 id, const QJsonObject& element) {
    Geometry geometry;
    if (element.value("k") == "s") {
        const auto points = element.value("pts").toArray();
        geometry.stroke = strokePath(points);
        geometry.singlePoint = geometry.stroke.elementCount() == 1;
        const auto radius = element.value("w").toDouble() / 2;
        const auto raw = geometry.singlePoint ? QRectF(geometry.stroke.currentPosition(), QSizeF(0, 0))
                                              : geometry.stroke.controlPointRect();
        geometry.bounds = raw.adjusted(-radius, -radius, radius, radius);
    } else geometry.bounds = elementBounds(element);
    const auto* previous = this->geometry(id);
    damage(previous ? previous->bounds.united(geometry.bounds) : geometry.bounds);
    geometry_.insert(id, std::move(geometry));
}

void BoardDocument::translateElement(QJsonObject& element, QPointF delta) {
    if (element.value("k") == "s") {
        auto points = element.value("pts").toArray();
        for (qsizetype i = 0; i + 1 < points.size(); i += 2) {
            points[i] = points.at(i).toDouble() + delta.x();
            points[i + 1] = points.at(i + 1).toDouble() + delta.y();
        }
        element.insert("pts", points);
    } else {
        element.insert("cx", center(element).x() + delta.x());
        element.insert("cy", center(element).y() + delta.y());
    }
}

void BoardDocument::reorder() {
    ordered_ = elements_.values();
    std::stable_sort(ordered_.begin(), ordered_.end(), [](const QJsonObject& a, const QJsonObject& b) {
        return a.value("z").toDouble() < b.value("z").toDouble();
    });
}

QJsonObject BoardDocument::snapshot() const {
    QJsonArray elements, checkpoints;
    for (const auto& element : ordered_) elements.append(element);
    for (const auto& mark : checkpoints_) checkpoints.append(mark);
    return {{"els", elements}, {"cpts", checkpoints}};
}

QRectF BoardDocument::elementBounds(const QJsonObject& element) {
    if (element.value("k") == "i") {
        const auto halfWidth = element.value("hw").toDouble();
        const auto halfHeight = element.value("hh").toDouble();
        QTransform rotation;
        rotation.translate(center(element).x(), center(element).y());
        rotation.rotateRadians(element.value("a").toDouble());
        return rotation.mapRect(QRectF(-halfWidth, -halfHeight, halfWidth * 2, halfHeight * 2));
    }
    const auto points = element.value("pts").toArray();
    if (points.size() < 2) return {};
    qreal left = points.at(0).toDouble(), right = left, top = points.at(1).toDouble(), bottom = top;
    for (qsizetype i = 2; i + 1 < points.size(); i += 2) {
        const auto x = points.at(i).toDouble(), y = points.at(i + 1).toDouble();
        left = std::min(left, x); right = std::max(right, x);
        top = std::min(top, y); bottom = std::max(bottom, y);
    }
    const auto radius = element.value("w").toDouble() / 2;
    return QRectF(QPointF(left, top), QPointF(right, bottom)).adjusted(-radius, -radius, radius, radius);
}

QRectF BoardDocument::bounds() const {
    QRectF area;
    for (const auto& geometry : geometry_) area = area.united(geometry.bounds);
    return area;
}

qint64 BoardDocument::hit(QPointF point, qreal tolerance) const {
    for (auto it = ordered_.rbegin(); it != ordered_.rend(); ++it) {
        const auto& element = *it;
        const auto id = elementId(element.value("id"));
        const auto* cached = geometry(id);
        if (!cached || !cached->bounds.adjusted(-tolerance, -tolerance, tolerance, tolerance).contains(point)) continue;
        if (element.value("k") == "i") return id;
        const auto limit = tolerance + element.value("w").toDouble() / 2;
        if (QLineF(point, cached->stroke.elementAt(0)).length() <= limit) return id;
        // The cubic control vertices are not part of the visible ink. Only
        // flatten a candidate after the bounds test, and never close the path.
        if (cached->stroke.elementCount() == 2) {
            if (segmentDistance(point, cached->stroke.elementAt(0), cached->stroke.elementAt(1)) <= limit) return id;
        } else if (!cached->singlePoint) {
            for (const auto& line : cached->stroke.toSubpathPolygons()) {
                for (qsizetype i = 1; i < line.size(); ++i)
                    if (segmentDistance(point, line[i - 1], line[i]) <= limit) return id;
            }
        }
    }
    return invalidId;
}

} // namespace videovibe
