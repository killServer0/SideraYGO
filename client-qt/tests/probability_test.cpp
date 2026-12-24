#include "probability_bigint.h"
#include "probability_engine.h"
#include "probability_tool.h"
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>
#include <atomic>
#include <cmath>

using namespace sidera;
using namespace sidera::probability;

namespace {
QVariantList makeSlots(const QList<QPair<QString,int>>& items) {
    QVariantList out;
    for (const auto& it : items) out.append(QVariantMap{{"name", it.first}, {"count", it.second}});
    return out;
}
QVariantMap singleNode(const QString& name, const QString& symbol = "gte", const QString& num = "1") {
    return QVariantMap{{"type", "single"}, {"cards", QVariantList{QVariantMap{{"name", name}, {"operator", "+"}}}}, {"symbol", symbol}, {"num", num}};
}
long double comb(int n, int k) {
    if (k < 0 || k > n) return 0;
    long double r = 1; for (int i = 1; i <= k; ++i) r = r * (n - k + i) / i; return r;
}
long double rate(int N, int n, int d) { return 1.0L - comb(N - n, d) / comb(N, d); }
const std::atomic<bool> neverCancelled{false};
}

class ProbabilityTest : public QObject {
    Q_OBJECT
private slots:
    void bigintBinomial() {
        QCOMPARE(binomial(100, 50), QStringLiteral("100891344545564193334812497256"));
        QCOMPARE(binomial(40, 5), QStringLiteral("658008"));
        QCOMPARE(binomial(60, 0), QStringLiteral("1"));
        QCOMPARE(binomial(52, 2), QStringLiteral("1326"));
        QCOMPARE(binomial(60, 30), QStringLiteral("118264581564861424"));
        QCOMPARE(binomial(5, 6), QStringLiteral("0"));
        // 大数 × 大数：C(200,100) 首尾数字与已知值一致
        QCOMPARE(binomial(200, 100), QStringLiteral("90548514656103281165404177077484163874504589675413336841320"));
    }
    void previewExpandsCombos() {
        const auto slotList = makeSlots({{"a",3},{"b",3},{"c",3},{"other",31}});
        const QVariantMap r = previewCondition(slotList, "a+b/c && a >= 1");
        QVERIFY(r.value("ok").toBool());
        QCOMPARE(r.value("expression").toString(), QStringLiteral("(a >= 1 && (b >= 1 || c >= 1)) && a >= 1"));
        // 不支持的关键字给出错误而不是崩溃
        const QVariantMap bad = previewCondition(slotList, "a >= ");
        QVERIFY(!bad.value("ok").toBool());
    }
    void exactInclusionExclusion() {
        const auto slotList = makeSlots({{"A",3},{"B",3},{"其他",34}});
        const QVariantMap r = exactCalculate(slotList, 5, "A >= 1 && B >= 1", {}, 0, -1, 0, -1, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        const long double expected = (1.0L - rate(40, 3, 5) - rate(40, 3, 5) + 1.0L - rate(40, 3, 5) - rate(40, 3, 5) + comb(34, 5) / comb(40, 5));
        // P(A≥1 且 B≥1) = 1 - P(无A) - P(无B) + P(无A且无B)
        const long double p = 1.0L - comb(37, 5) / comb(40, 5) - comb(37, 5) / comb(40, 5) + comb(34, 5) / comb(40, 5);
        (void)expected;
        QVERIFY2(std::fabs(r.value("probability").toDouble() - double(p) * 100.0) < 1e-6, qPrintable(QString::number(r.value("probability").toDouble(), 'f', 12)));
        QCOMPARE(r.value("total").toString(), QStringLiteral("658008"));
        QCOMPARE(r.value("method").toString(), QStringLiteral("精确计算"));
        QCOMPARE(r.value("nodeProbs").toList().size(), 0);
    }
    void exactComboShorthand() {
        const auto slotList = makeSlots({{"a",3},{"b",3},{"c",3},{"other",31}});
        const QVariantMap r1 = exactCalculate(slotList, 5, "a+b/c", {}, 0, -1, 0, -1, neverCancelled, nullptr);
        const long double pA = rate(40, 3, 5);
        // b=0、c=0 的起手从 3 张 a + 31 张其他（共 34 张）里取 5 张，其中 a=0 为 C(31,5)。
        const long double exact = pA - (comb(34, 5) - comb(31, 5)) / comb(40, 5);
        QVERIFY2(std::fabs(r1.value("probability").toDouble() - double(exact) * 100.0) < 1e-6, qPrintable(QString::number(r1.value("probability").toDouble(), 'f', 12)));
    }
    void exactProsperityRescue() {
        const auto slotList = makeSlots({{"A",3},{"金谦",1},{"其他",36}});
        const long double base = rate(40, 3, 5);
        const long double openPotNoA = comb(36, 4) / comb(40, 5);
        const long double flipHit = 1.0L - comb(32, 3) / comb(35, 3);
        const long double expected = base + openPotNoA * flipHit;
        const QVariantMap r = exactCalculate(slotList, 5, "a >= 1", {}, 3, 1, 0, -1, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        QVERIFY2(std::fabs(r.value("probability").toDouble() - double(expected) * 100.0) < 1e-4, qPrintable(QString::number(r.value("probability").toDouble(), 'f', 10)));
        QCOMPARE(r.value("method").toString(), QStringLiteral("精确计算(金谦翻3)"));
        // 强贪 1 次：起手恰含强贪壶且不满足条件时，翻 10 抽 2 可救
        const auto slotQ = makeSlots({{"A",3},{"强贪",3},{"其他",34}});
        const long double qBase = rate(40, 3, 5);
        // 直接枚举起手 q 张强贪、0 张 A（q≥1），按工具同款模型视为从剩余 35 张中抽 2*min(q,3,floor(R/12)) 张
        long double rescue = 0;
        for (int q = 1; q <= 3; ++q) {
            const long double pOpen = comb(3, q) * comb(34, 5 - q) / comb(40, 5);
            const int drawN = 2 * std::min({q, 3, 35 / 12});
            const long double pHit = 1.0L - comb(35 - 3, drawN) / comb(35, drawN);
            rescue += pOpen * pHit;
        }
        const QVariantMap rq = exactCalculate(slotQ, 5, "a >= 1", {}, 0, -1, 3, 1, neverCancelled, nullptr);
        QVERIFY2(std::fabs(rq.value("probability").toDouble() - double(qBase + rescue) * 100.0) < 1e-3, qPrintable(QString::number(rq.value("probability").toDouble(), 'f', 10)));
        QCOMPARE(rq.value("method").toString(), QStringLiteral("精确计算(强贪x3)"));
    }
    void builderTreeMatchesManualAndNodeProbs() {
        const auto slotList = makeSlots({{"A",3},{"B",3},{"其他",34}});
        const QVariantMap tree{{"type","and"},{"drawX",0},{"children", QVariantList{singleNode("A"), singleNode("B")}}};
        const QVariantMap r = exactCalculate(slotList, 5, "", tree, 0, -1, 0, -1, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        const QVariantMap m = exactCalculate(slotList, 5, "A >= 1 && B >= 1", {}, 0, -1, 0, -1, neverCancelled, nullptr);
        QVERIFY(std::fabs(r.value("probability").toDouble() - m.value("probability").toDouble()) < 1e-9);
        const QVariantList np = r.value("nodeProbs").toList();
        QCOMPARE(np.size(), 3);
        QVERIFY(std::fabs(np[0].toDouble() - r.value("probability").toDouble()) < 1e-9);
        QVERIFY(std::fabs(np[1].toDouble() - double(rate(40, 3, 5)) * 100.0) < 1e-6);
        QVERIFY(std::fabs(np[2].toDouble() - double(rate(40, 3, 5)) * 100.0) < 1e-6);
        // 非法树：条件引用不存在的卡名应抛出 ProbError
        const QVariantMap badTree{{"type","and"},{"drawX",0},{"children", QVariantList{singleNode("不存在的卡")}}};
        bool threw = false;
        try { exactCalculate(slotList, 5, "", badTree, 0, -1, 0, -1, neverCancelled, nullptr); }
        catch (const ProbError&) { threw = true; }
        QVERIFY(threw);
    }
    void builderGroupDrawX() {
        const auto slotList = makeSlots({{"A",3},{"B",3},{"其他",34}});
        // 根 and：条件 A≥1 用起手 5 张；条件组 drawX=1 的 B≥1 用起手 + 额外 1 张（累计 6 张）
        const QVariantMap inner{{"type","and"},{"drawX",1},{"children", QVariantList{singleNode("B")}}};
        const QVariantMap tree{{"type","and"},{"drawX",0},{"children", QVariantList{singleNode("A"), inner}}};
        const QVariantMap r = exactCalculate(slotList, 5, "", tree, 0, -1, 0, -1, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        const QVariantList np = r.value("nodeProbs").toList();
        QCOMPARE(np.size(), 4);
        QVERIFY2(std::fabs(np[1].toDouble() - double(rate(40, 3, 5)) * 100.0) < 1e-6, qPrintable(QStringLiteral("np=%1,%2,%3,%4").arg(np[0].toDouble()).arg(np[1].toDouble()).arg(np[2].toDouble()).arg(np[3].toDouble())));
        QVERIFY2(std::fabs(np[3].toDouble() - double(rate(40, 3, 6)) * 100.0) < 1e-6, qPrintable(QStringLiteral("np3=%1 expected=%2").arg(np[3].toDouble()).arg(double(rate(40, 3, 6)) * 100.0)));
        QVERIFY(r.value("method").toString().contains(QStringLiteral("条件组抽卡")));
        // 起手 + 最大额外抽超过卡组总数应抛出 ProbError
        bool overflowThrew = false;
        try { exactCalculate(makeSlots({{"A",3}}), 3, "", tree, 0, -1, 0, -1, neverCancelled, nullptr); }
        catch (const ProbError&) { overflowThrew = true; }
        QVERIFY(overflowThrew);
    }
    void monteCarloApproximatesExact() {
        const auto slotList = makeSlots({{"A",3},{"B",3},{"其他",34}});
        const QVariantMap r = monteCarloCalculate(slotList, 5, "A >= 1", {}, 0, -1, 0, -1, 40000, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        const double exact = double(rate(40, 3, 5)) * 100.0;
        QVERIFY2(std::fabs(r.value("probability").toDouble() - exact) < 1.0, qPrintable(QString::number(r.value("probability").toDouble(), 'f', 4)));
        QCOMPARE(r.value("total").toString(), QStringLiteral("40000"));
        QCOMPARE(r.value("method").toString(), QStringLiteral("Montecarlo模拟"));
    }
    void flipTool() {
        // N=5, A=1, B=1, 起手2, 翻3：前提为起手恰含 A+壶，条件概率 100%，前提概率 1/10
        const QVariantMap r = flipCalculate(5, 1, 1, 2, 3);
        QVERIFY(r.value("possible").toBool());
        QVERIFY(std::fabs(r.value("conditional").toDouble() - 1.0) < 1e-12);
        QVERIFY(std::fabs(r.value("setup").toDouble() - 0.1) < 1e-12);
        QVERIFY(std::fabs(r.value("joint").toDouble() - 0.1) < 1e-12);
        // 不存在的起手前提：A=0
        const QVariantMap bad = flipCalculate(40, 0, 3, 5, 3);
        QVERIFY(!bad.value("possible").toBool());
        QVERIFY(bad.value("conditionalText").toString().contains(QStringLiteral("前提不可能")));
        // 错误参数抛 ProbError
        bool flipThrew = false;
        try { flipCalculate(40, 3, 3, 5, 4); } catch (const ProbError&) { flipThrew = true; }
        QVERIFY(flipThrew);
        flipThrew = false;
        try { flipCalculate(5, 4, 4, 2, 3); } catch (const ProbError&) { flipThrew = true; }
        QVERIFY(flipThrew);
    }
    void handRateSingleAndCombo() {
        const QVariantMap s = rateSingle(40, 5, 90);
        QVERIFY(s.value("ok").toBool());
        const QVariantList series = s.value("series").toList();
        QCOMPARE(series.size(), 16);
        const double p3 = double(rate(40, 3, 5)) * 100.0;
        QVERIFY(std::fabs(series[3].toMap().value("percent").toDouble() - p3) < 1e-6);
        for (int i = 1; i < series.size(); ++i) QVERIFY(series[i].toMap().value("percent").toDouble() >= series[i - 1].toMap().value("percent").toDouble());
        const int solved = s.value("solved").toInt();
        QVERIFY(solved >= 1);
        QVERIFY(series[solved].toMap().value("percent").toDouble() >= 90.0);
        QVERIFY(series[solved - 1].toMap().value("percent").toDouble() < 90.0);
        // 组合单行（目标卡变动）应与单卡结果一致（四舍五入到 2 位）
        const QVariantMap c = rateCombo(QVariantList{QVariantMap{{"op", "+"}, {"name", "A"}, {"base", 3}}}, 40, 5, 90, false, 0);
        QVERIFY(c.value("ok").toBool());
        const QVariantList cs = c.value("series").toList();
        for (int n = 0; n <= 15; ++n) QVERIFY(std::fabs(cs[n].toMap().value("percent").toDouble() - std::round(series[n].toMap().value("percent").toDouble() * 100.0) / 100.0) < 1e-9);
        // 组合 A + B：P(A≥1 且 B≥1)，3 张 A、3 张 B、34 其他
        const QVariantMap ab = rateCombo(QVariantList{QVariantMap{{"op", "+"}, {"name", "A"}, {"base", 3}}, QVariantMap{{"op", "+"}, {"name", "B"}, {"base", 3}}}, 40, 5, 50, false, 1);
        QVERIFY(ab.value("ok").toBool());
        const long double pAB = 1.0L - comb(37, 5) / comb(40, 5) - comb(37, 5) / comb(40, 5) + comb(34, 5) / comb(40, 5);
        QVERIFY(std::fabs(ab.value("series").toList()[3].toMap().value("percent").toDouble() - double(pAB) * 100.0) < 0.01);
        // 或组合 A / B：P(A≥1 或 B≥1) = 1 - C(34,5)/C(40,5)
        const QVariantMap orr = rateCombo(QVariantList{QVariantMap{{"op", "+"}, {"name", "A"}, {"base", 3}}, QVariantMap{{"op", "/"}, {"name", "B"}, {"base", 3}}}, 40, 5, 50, true, 0);
        QVERIFY(orr.value("ok").toBool());
        // linked 模式从 n=1 起画：两行各 1 张时 P(A≥1 或 B≥1) = 1 - C(38,5)/C(40,5)
        const long double pOr1 = 1.0L - comb(38, 5) / comb(40, 5);
        const QVariantList orSeries = orr.value("series").toList();
        QCOMPARE(orSeries.size(), 15);
        QVERIFY(std::fabs(orSeries[0].toMap().value("percent").toDouble() - double(pOr1) * 100.0) < 0.01);
        // 非法输入
        bool comboThrew = false;
        try { rateCombo(QVariantList{QVariantMap{{"op","+"},{"name","A"},{"base",3}}, QVariantMap{{"op","+"},{"name","A"},{"base",2}}}, 40, 5, 90, false, 0); } catch (const ProbError&) { comboThrew = true; }
        QVERIFY(comboThrew);
    }
    void sideSwapCompare() {
        const auto mainList = makeSlots({{"A",3},{"B",3},{"C",34}});
        const QVariantList side{QVariantMap{{"name","B"},{"count",3}}, QVariantMap{{"name","C"},{"count",3}}};
        const QVariantMap r = sideCompare(mainList, side, "a >= 1 && b >= 1", 5, "B", 1, "A", 1);
        QVERIFY(r.value("ok").toBool());
        const long double before = (1.0L - comb(37, 5) / comb(40, 5) - comb(37, 5) / comb(40, 5) + comb(34, 5) / comb(40, 5)) * 100.0L;
        const long double after = (1.0L - comb(38, 5) / comb(40, 5) - comb(36, 5) / comb(40, 5) + comb(34, 5) / comb(40, 5)) * 100.0L;
        QVERIFY2(std::fabs(r.value("before").toDouble() - double(before)) < 1e-6, qPrintable(QString::number(r.value("before").toDouble(), 'f', 10)));
        QVERIFY2(std::fabs(r.value("after").toDouble() - double(after)) < 1e-6, qPrintable(QString::number(r.value("after").toDouble(), 'f', 10)));
        bool foundA = false, foundB = false;
        for (const QVariant& v : r.value("rows").toList()) {
            const QVariantMap row = v.toMap();
            if (row.value("name").toString() == "A") { foundA = true; QCOMPARE(row.value("countBefore").toInt(), 3); QCOMPARE(row.value("countAfter").toInt(), 2); QVERIFY(row.value("delta").toDouble() < 0); }
            if (row.value("name").toString() == "B") { foundB = true; QCOMPARE(row.value("countBefore").toInt(), 3); QCOMPARE(row.value("countAfter").toInt(), 4); QVERIFY(row.value("delta").toDouble() > 0); }
        }
        QVERIFY(foundA && foundB);
        // 非法：同名换入换出、备牌超 15、换出数量不足
        auto throws = [&](auto fn) { try { fn(); } catch (const ProbError&) { return true; } return false; };
        QVERIFY(throws([&]{ sideCompare(mainList, side, "a >= 1", 5, "A", 1, "A", 1); }));
        QVERIFY(throws([&]{ sideCompare(mainList, QVariantList{QVariantMap{{"name","B"},{"count",16}}}, "a >= 1", 5, "B", 1, "A", 1); }));
        QVERIFY(throws([&]{ sideCompare(mainList, side, "a >= 1", 5, "B", 4, "A", 1); }));
        QVERIFY(throws([&]{ sideCompare(mainList, side, "a >= 1", 5, "B", 1, "A", 4); }));
    }
    void cutlineInvariants() {
        const QVariantMap r = cutline(8, 3, 2, 0, true, 0, 0, false, false, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        const QVariantList rows = r.value("final").toList();
        QCOMPARE(rows.size(), 10); // W+D<=3 的全部组合
        double totalN = 0, totalCut = 0;
        bool threeZeroSafe = false;
        for (const QVariant& v : rows) {
            const QVariantMap row = v.toMap();
            totalN += row.value("avgN").toDouble();
            totalCut += row.value("avgCut").toDouble();
            QVERIFY(row.value("rate").toDouble() >= 0.0 && row.value("rate").toDouble() <= 1.0);
            if (row.value("w").toInt() == 3 && row.value("d").toInt() == 0) { threeZeroSafe = row.value("rate").toDouble() >= 0.95; QVERIFY(row.value("rate").toDouble() > 0.999); }
        }
        QVERIFY(std::fabs(totalN - 8.0) < 1e-6);
        QVERIFY(std::fabs(totalCut - 2.0) < 1e-6);
        QVERIFY(threeZeroSafe);
        QVERIFY(r.value("summary").toString().contains(QStringLiteral("3-0-0")));
        const QVariantList trace = r.value("trace").toList();
        QCOMPARE(trace.size(), 3);
        QVERIFY(std::fabs(trace[0].toMap().value("total").toDouble() - 8.0) < 1e-6);
        QVERIFY(!r.value("standing").toList().isEmpty());
        // 参数校验
        auto throws2 = [&](auto fn) { try { fn(); } catch (const ProbError&) { return true; } return false; };
        QVERIFY(throws2([&]{ cutline(1, 3, 1, 0, true, 0, 0, false, false, neverCancelled, nullptr); }));
        QVERIFY(throws2([&]{ cutline(8, 3, 9, 0, true, 0, 0, false, false, neverCancelled, nullptr); }));
        QVERIFY(throws2([&]{ cutline(8, 3, 2, 0, true, 5, 5, false, false, neverCancelled, nullptr); }));
        // 奇数人数：第 3 轮前垫底退赛，最终人数 X-1
        const QVariantMap odd = cutline(9, 3, 2, 0, true, 0, 0, false, false, neverCancelled, nullptr);
        QVERIFY(odd.value("ok").toBool());
        double oddN = 0; for (const QVariant& v : odd.value("final").toList()) oddN += v.toMap().value("avgN").toDouble();
        QVERIFY(std::fabs(oddN - 8.0) < 1e-6);
    }
    void desiresStatsInvariants() {
        QVariantList deck = makeSlots({{"强欲而金满之壶",3},{"灰流丽",3},{"其他",34}});
        const QVariantMap r = desires(deck, "强欲而金满之壶", 1, true, 3000, neverCancelled, nullptr);
        QVERIFY(r.value("ok").toBool());
        QCOMPARE(r.value("simulations").toInt(), 3000);
        const double first = double(r.value("firstPot").toDouble()) / 3000.0;
        QVERIFY2(std::fabs(first - double(rate(40, 3, 5))) < 0.025, qPrintable(QString::number(first, 'f', 5)));
        QCOMPARE(r.value("firedGE1").toInt(), r.value("firstPot").toInt());
        QCOMPARE(r.value("firedGE2").toInt(), 0);
        QVERIFY(r.value("avail2").toInt() <= r.value("firedGE1").toInt());
        long long f1 = 0, d1 = 0, d2 = 0;
        bool potRow = false;
        for (const QVariant& v : r.value("rows").toList()) {
            const QVariantMap row = v.toMap();
            f1 += row.value("f1").toLongLong(); d1 += row.value("d1").toLongLong(); d2 += row.value("d2").toLongLong();
            if (row.value("isPot").toBool()) potRow = true;
        }
        QVERIFY(potRow);
        QCOMPARE(f1, 10LL * r.value("firedGE1").toLongLong());
        QCOMPARE(d1, 2LL * r.value("firedGE1").toLongLong());
        QCOMPARE(d2, 0LL);
        QVERIFY(!r.value("showOthers").toBool());
        // 三次上限 + 第二张可发动：实际发动第 2 次应不超过 可发动次数
        const QVariantMap r3 = desires(deck, "强欲而金满之壶", 3, true, 3000, neverCancelled, nullptr);
        QVERIFY(r3.value("ok").toBool());
        QVERIFY(r3.value("firedGE2").toInt() <= r3.value("avail2").toInt());
        QVERIFY(r3.value("avail2").toInt() <= r3.value("firedGE1").toInt());
        // 第二张不发动：永远只有 1 次
        const QVariantMap rOff = desires(deck, "强欲而金满之壶", 3, false, 1500, neverCancelled, nullptr);
        QVERIFY(rOff.value("ok").toBool());
        QCOMPARE(rOff.value("firedGE2").toInt(), 0);
        // 校验：卡组不足 17、卡组中没有该卡、非法上限
        auto throws3 = [&](auto fn) { try { fn(); } catch (const ProbError&) { return true; } return false; };
        QVERIFY(throws3([&]{ desires(makeSlots({{"强欲而金满之壶",1},{"其他",10}}), "强欲而金满之壶", 1, true, 100, neverCancelled, nullptr); }));
        QVERIFY(throws3([&]{ desires(deck, "不存在的壶", 1, true, 100, neverCancelled, nullptr); }));
        QVERIFY(throws3([&]{ desires(deck, "强欲而金满之壶", 4, true, 100, neverCancelled, nullptr); }));
    }
    void recordsCompareAndCsv() {
        QTemporaryDir dir; QVERIFY(dir.isValid());
        const QString path = QDir(dir.path()).filePath("probability-records.json");
        ProbabilityTool tool;
        tool.setRecordsFile(path);
        const QVariantMap a{{"probability", 33.7535}, {"probabilityText", "33.75350000000000000000%"}, {"valid", "222111"}, {"total", "40"}, {"draws", "5"},
            {"totalCombinations", "658008"}, {"condition", "a >= 1"}, {"method", "精确计算"}, {"cards", QVariantList{QVariantMap{{"name","A"},{"count",3}}, QVariantMap{{"name","B"},{"count",34}}}}};
        const QVariantMap b{{"probability", 36.5}, {"probabilityText", "36.50000000000000000000%"}, {"valid", "240000"}, {"total", "40"}, {"draws", "5"},
            {"totalCombinations", "658008"}, {"condition", "a >= 1 && b >= 1"}, {"method", "Montecarlo模拟"}, {"cards", QVariantList{QVariantMap{{"name","A"},{"count",4}}, QVariantMap{{"name","B"},{"count",33}}}}};
        const QVariantMap addedA = tool.addRecord(a);
        const QVariantMap addedB = tool.addRecord(b);
        QVERIFY(addedA.contains("date"));
        QCOMPARE(tool.calculationRecords().size(), 2);
        const QVariantMap cmp = tool.compareRecords(0, 1);
        QVERIFY(cmp.value("ok").toBool());
        QVERIFY(std::fabs(cmp.value("probabilityDelta").toDouble() - 2.7465) < 1e-6);
        QCOMPARE(cmp.value("conditionA").toString(), QStringLiteral("a >= 1"));
        bool foundDiff = false;
        for (const QVariant& v : cmp.value("cards").toList()) { const QVariantMap row = v.toMap(); if (row.value("name").toString() == "A") { QCOMPARE(row.value("delta").toInt(), 1); foundDiff = true; } }
        QVERIFY(foundDiff);
        const QString csv = tool.exportRecordsCsv();
        QVERIFY(csv.startsWith(QChar(0xFEFF)));
        QVERIFY(csv.contains(QStringLiteral("日期,概率,卡组总数,抽卡数,满足条件的组合数,总组合数,逻辑判断条件,计算方式,A卡名,A数量")));
        QVERIFY(csv.contains(QStringLiteral("33.75350000000000000000%")));
        QVERIFY(csv.contains(QStringLiteral("AA卡名")));
        // 引号/逗号转义
        tool.addRecord(QVariantMap{{"probability", 1.0}, {"probabilityText", "1%"}, {"condition", "a >= 1 && (b == 2, \"c\")"}, {"method", "精确计算"}, {"cards", QVariantList{}}});
        QVERIFY(tool.exportRecordsCsv().contains(QStringLiteral("\"a >= 1 && (b == 2, \"\"c\"\")\"")));
        // 持久化：新实例从文件恢复
        ProbabilityTool reloaded;
        reloaded.setRecordsFile(path);
        QCOMPARE(reloaded.calculationRecords().size(), 3);
        // 导出文件
        const QString csvPath = QDir(dir.path()).filePath("records.csv");
        QVERIFY(tool.saveRecordsCsv(csvPath));
        QFile f(csvPath); QVERIFY(f.open(QIODevice::ReadOnly)); const QByteArray bytes = f.readAll();
        QVERIFY(bytes.startsWith("\xEF\xBB\xBF"));
        // 删除与清空
        QVERIFY(tool.removeRecord(1));
        QCOMPARE(tool.calculationRecords().size(), 2);
        tool.clearRecords();
        QCOMPARE(tool.calculationRecords().size(), 0);
    }
    void toolAsyncSignalsAndCancel() {
        ProbabilityTool tool;
        QSignalSpy finished(&tool, &ProbabilityTool::calculationFinished);
        const auto slotList = makeSlots({{"A",3},{"其他",37}});
        const QVariantMap started = tool.calculateExact(slotList, 5, "a >= 1", {}, 0, -1, 0, -1);
        QVERIFY(started.value("ok").toBool());
        QTRY_VERIFY_WITH_TIMEOUT(!tool.busy(), 10000);
        QVERIFY(finished.count() >= 1);
        const QList<QVariant> args = finished.last();
        QCOMPARE(args.at(0).toString(), QStringLiteral("exact"));
        const QVariantMap res = args.at(1).toMap();
        QVERIFY(res.value("ok").toBool());
        QVERIFY(std::fabs(res.value("probability").toDouble() - double(rate(40, 3, 5)) * 100.0) < 1e-6);
        // 同步错误信息（非法表达式）也通过 finished 返回
        tool.calculateExact(slotList, 5, "a >=", {}, 0, -1, 0, -1);
        QTRY_VERIFY_WITH_TIMEOUT(!tool.busy(), 10000);
        QCOMPARE(finished.count(), 2);
        QVERIFY(!finished.last().at(1).toMap().value("ok").toBool());
        // 大数据量下取消
        tool.calculateMonteCarlo(makeSlots({{"A",3},{"B",3},{"其他",54}}), 7, "a >= 1 && b >= 1", {}, 0, -1, 0, -1, 100000000);
        QTest::qWait(20);
        tool.cancel();
        QTRY_VERIFY_WITH_TIMEOUT(!tool.busy(), 10000);
        QVERIFY(!finished.last().at(1).toMap().value("ok").toBool());
    }
};

QTEST_GUILESS_MAIN(ProbabilityTest)
#include "probability_test.moc"
