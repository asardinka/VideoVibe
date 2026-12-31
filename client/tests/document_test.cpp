#include "board_document.h"

int main() {
    videovibe::BoardDocument document;
    document.load(QJsonObject{{"cps", QJsonArray{2, 8, 24}}});
    if (document.checkpoints().value(2).value("x") != 8) return 1;

    const QJsonObject mark{{"t", "cp"}, {"n", 4}, {"x", 10}, {"y", 20}};
    const QJsonObject invalid{{"t", "cp"}, {"n", 10}, {"x", 8}, {"y", 20}};
    document.apply(QJsonArray{mark, invalid});
    if (document.checkpoints().size() != 2) return 2;

    videovibe::BoardDocument restored;
    restored.load(document.snapshot());
    if (restored.checkpoints() != document.checkpoints()) return 3;
    restored.apply(QJsonArray{QJsonObject{{"t", "cpx"}, {"n", 4}}});
    if (restored.checkpoints().keys() != QList<int>{2}) return 4;
    if (document.checkpoints().size() != 2) return 5;

    // Saving a transformed stroke must not change the earlier document.
    const QJsonObject stroke{{"id", 1}, {"k", "s"}, {"w", 3}, {"pts", QJsonArray{2, 4, 8, 10}}};
    document.apply(QJsonArray{QJsonObject{{"t", "add"}, {"els", QJsonArray{stroke}}}});
    restored.load(document.snapshot());
    const QJsonArray selected{1};
    restored.apply(QJsonArray{QJsonObject{{"t", "mov"}, {"ids", selected}, {"dx", 5}, {"dy", -2}}});
    if (restored.element(1).value("pts").toArray() != QJsonArray{7, 2, 13, 8}) return 6;
    if (document.element(1).value("pts") != stroke.value("pts")) return 7;
    restored.apply(QJsonArray{QJsonObject{{"t", "del"}, {"ids", selected}}});
    if (!restored.elements().isEmpty() || restored.geometry(1)) return 8;
    if (!restored.canSnapshot()) return 9;
    restored.apply(QJsonArray{QJsonObject{{"t", "future_operation"}}});
    return restored.canSnapshot() ? 10 : 0;
}
