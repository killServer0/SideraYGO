#include "probability_engine.h"
#include "probability_bigint.h"
#include <QMap>
#include <QRegularExpression>
#include <QSet>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <map>
#include <memory>
#include <random>
#include <set>
#include <unordered_map>

namespace sidera::probability {
namespace {

QString varName(int index) { return index < 26 ? QString(QChar('a' + index)) : QStringLiteral("a") + QChar('a' + index - 26); }
int varIndex(const QString& name) {
    const QString lc = name.toLower();
    if (lc.size() == 1) { const int c = lc.at(0).unicode() - 'a'; if (c >= 0 && c < 26) return c; }
    if (lc.size() == 2 && lc.at(0) == 'a') { const int c = lc.at(1).unicode() - 'a'; if (c >= 0 && c < 26) return 26 + c; }
    return -1;
}

struct Deck { std::vector<int> counts; QStringList names; int total = 0; };
Deck readSlots(const QVariantList& list) {
    Deck deck; QSet<QString> seen;
    for (const auto& value : list) {
        const QVariantMap map = value.toMap();
        const QString name = map.value(QStringLiteral("name")).toString().trimmed();
        bool ok = false; int count = map.value(QStringLiteral("count")).toString().toInt(&ok);
        if (!ok) count = map.value(QStringLiteral("count")).toInt();
        if (count < 0) throw ProbError(QStringLiteral("卡位数量不能为负数"));
        if (!name.isEmpty()) {
            if (seen.contains(name)) throw ProbError(QStringLiteral("卡名重复：%1").arg(name));
            seen.insert(name);
        }
        deck.names.append(name); deck.counts.push_back(count); deck.total += count;
    }
    return deck;
}

// 精确组合数：质因数分解累乘，避免大数除法。
class CombCache {
public:
    const BigUInt& get(int n, int k) {
        if (k < 0 || k > n) return zero_;
        if (k > n - k) k = n - k;
        const uint64_t key = (uint64_t(n) << 32) | uint32_t(k);
        auto it = cache_.find(key); if (it != cache_.end()) return it->second;
        std::map<int, int> exps;
        for (int v = n - k + 1; v <= n; ++v) { int x = v; for (int p = 2; p * p <= x; ++p) while (x % p == 0) { ++exps[p]; x /= p; } if (x > 1) ++exps[x]; }
        for (int v = 2; v <= k; ++v) { int x = v; for (int p = 2; p * p <= x; ++p) while (x % p == 0) { --exps[p]; x /= p; } if (x > 1) --exps[x]; }
        BigUInt result(1);
        for (const auto& e : exps) for (int i = 0; i < e.second; ++i) result.multiplySmall(uint64_t(e.first));
        return cache_.emplace(key, result).first->second;
    }
private:
    std::unordered_map<uint64_t, BigUInt> cache_; BigUInt zero_;
};

// ---------- 条件表达式 ----------
struct Expr {
    enum Op { Number, Variable, Add, Sub, Mul, Div, Mod, Neg, Not, Gt, Ge, Lt, Le, Eq, Ne, And, Or };
    Op op = Number; double number = 0; int variable = -1;
    std::unique_ptr<Expr> a, b;
};
struct Token { enum Kind { Num, Ident, Symbol, End } kind = End; QString text; };
class ExprParser {
public:
    ExprParser(const QString& source, int variableCount) : variableCount_(variableCount) {
        int i = 0; const int n = source.size();
        while (i < n) {
            const QChar c = source.at(i);
            if (c.isSpace()) { ++i; continue; }
            if (c.isDigit()) { const int s = i; while (i < n && (source.at(i).isDigit() || source.at(i) == '.')) ++i; tokens_.append(Token{Token::Num, source.mid(s, i - s)}); continue; }
            if (c.isLetter()) { const int s = i; while (i < n && source.at(i).isLetter()) ++i; tokens_.append(Token{Token::Ident, source.mid(s, i - s)}); continue; }
            const QString two = source.mid(i, 2);
            if (two == ">=" || two == "<=" || two == "==" || two == "!=" || two == "&&" || two == "||") { tokens_.append(Token{Token::Symbol, two}); i += 2; continue; }
            if (QStringLiteral("+-*/%()<>!").contains(c)) { tokens_.append(Token{Token::Symbol, QString(c)}); ++i; continue; }
            throw ProbError(QStringLiteral("条件表达式包含无法识别的字符：%1").arg(c));
        }
        tokens_.append(Token{Token::End, {}});
    }
    std::unique_ptr<Expr> parse() {
        auto e = parseOr();
        if (peek().kind != Token::End) throw ProbError(QStringLiteral("条件表达式多出无法解析的部分“%1”").arg(peek().text));
        return e;
    }
private:
    const Token& peek() const { return tokens_.at(pos_); }
    bool accept(const QString& op) { if (peek().kind == Token::Symbol && peek().text == op) { ++pos_; return true; } return false; }
    std::unique_ptr<Expr> binary(Expr::Op op, std::unique_ptr<Expr> a, std::unique_ptr<Expr> b) { auto e = std::make_unique<Expr>(); e->op = op; e->a = std::move(a); e->b = std::move(b); return e; }
    std::unique_ptr<Expr> parseOr() { auto l = parseAnd(); while (accept("||")) l = binary(Expr::Or, std::move(l), parseAnd()); return l; }
    std::unique_ptr<Expr> parseAnd() { auto l = parseCompare(); while (accept("&&")) l = binary(Expr::And, std::move(l), parseCompare()); return l; }
    std::unique_ptr<Expr> parseCompare() {
        auto l = parseAdd();
        for (;;) {
            Expr::Op op;
            if (accept(">")) op = Expr::Gt; else if (accept(">=")) op = Expr::Ge; else if (accept("<")) op = Expr::Lt;
            else if (accept("<=")) op = Expr::Le; else if (accept("==")) op = Expr::Eq; else if (accept("!=")) op = Expr::Ne; else return l;
            l = binary(op, std::move(l), parseAdd());
        }
    }
    std::unique_ptr<Expr> parseAdd() { auto l = parseMul(); for (;;) { if (accept("+")) l = binary(Expr::Add, std::move(l), parseMul()); else if (accept("-")) l = binary(Expr::Sub, std::move(l), parseMul()); else return l; } }
    std::unique_ptr<Expr> parseMul() { auto l = parseUnary(); for (;;) { if (accept("*")) l = binary(Expr::Mul, std::move(l), parseUnary()); else if (accept("/")) l = binary(Expr::Div, std::move(l), parseUnary()); else if (accept("%")) l = binary(Expr::Mod, std::move(l), parseUnary()); else return l; } }
    std::unique_ptr<Expr> parseUnary() {
        if (accept("!")) { auto e = std::make_unique<Expr>(); e->op = Expr::Not; e->a = parseUnary(); return e; }
        if (accept("-")) { auto e = std::make_unique<Expr>(); e->op = Expr::Neg; e->a = parseUnary(); return e; }
        return parsePrimary();
    }
    std::unique_ptr<Expr> parsePrimary() {
        if (accept("(")) { auto e = parseOr(); if (!accept(")")) throw ProbError(QStringLiteral("条件表达式缺少右括号")); return e; }
        const Token t = peek();
        if (t.kind == Token::Num) { ++pos_; auto e = std::make_unique<Expr>(); e->op = Expr::Number; e->number = t.text.toDouble(); return e; }
        if (t.kind == Token::Ident) {
            ++pos_; const int idx = varIndex(t.text);
            if (idx < 0) throw ProbError(QStringLiteral("条件表达式包含未知变量“%1”（卡名需与卡位一致）").arg(t.text));
            if (idx >= variableCount_) throw ProbError(QStringLiteral("变量“%1”超出已设置卡位范围").arg(t.text));
            auto e = std::make_unique<Expr>(); e->op = Expr::Variable; e->variable = idx; return e;
        }
        throw ProbError(QStringLiteral("条件表达式不完整"));
    }
    int variableCount_; QVector<Token> tokens_; int pos_ = 0;
};
double evalExpr(const Expr& e, const int* c) {
    switch (e.op) {
    case Expr::Number: return e.number;
    case Expr::Variable: return double(c[e.variable]);
    case Expr::Add: return evalExpr(*e.a, c) + evalExpr(*e.b, c);
    case Expr::Sub: return evalExpr(*e.a, c) - evalExpr(*e.b, c);
    case Expr::Mul: return evalExpr(*e.a, c) * evalExpr(*e.b, c);
    case Expr::Div: { const double r = evalExpr(*e.b, c); if (r == 0) throw ProbError(QStringLiteral("条件中除数为 0")); const double l = evalExpr(*e.a, c); return l / r; }
    case Expr::Mod: { const double r = evalExpr(*e.b, c); if (r == 0) throw ProbError(QStringLiteral("条件中取模为 0")); const double l = evalExpr(*e.a, c); return std::fmod(l, r); }
    case Expr::Neg: return -evalExpr(*e.a, c);
    case Expr::Not: return evalExpr(*e.a, c) == 0 ? 1 : 0;
    case Expr::Gt: { const double l = evalExpr(*e.a, c); const double r = evalExpr(*e.b, c); return l > r; }
    case Expr::Ge: { const double l = evalExpr(*e.a, c); const double r = evalExpr(*e.b, c); return l >= r; }
    case Expr::Lt: { const double l = evalExpr(*e.a, c); const double r = evalExpr(*e.b, c); return l < r; }
    case Expr::Le: { const double l = evalExpr(*e.a, c); const double r = evalExpr(*e.b, c); return l <= r; }
    case Expr::Eq: { const double l = evalExpr(*e.a, c); const double r = evalExpr(*e.b, c); return l == r; }
    case Expr::Ne: { const double l = evalExpr(*e.a, c); const double r = evalExpr(*e.b, c); return l != r; }
    case Expr::And: return evalExpr(*e.a, c) != 0 && evalExpr(*e.b, c) != 0;
    case Expr::Or: return evalExpr(*e.a, c) != 0 || evalExpr(*e.b, c) != 0;
    }
    return 0;
}
bool evalCond(const Expr& e, const int* counts) { return evalExpr(e, counts) != 0; }

// 组合简写展开：a+b/c -> (a >= 1 && (b >= 1 || c >= 1))；仅含 [a-z] 变量与 + /。
QString expandCombo(const QString& condition) {
    static const QRegularExpression re(QStringLiteral("[a-z]{1,2}(?:\\s*[+/]\\s*[a-z]{1,2})+"));
    QString result; int last = 0;
    auto it = re.globalMatch(condition);
    while (it.hasNext()) {
        const auto m = it.next(); if (!m.captured(0).contains('/')) continue;
        result += condition.mid(last, m.capturedStart() - last);
        QStringList parts;
        for (const QString& term : m.captured(0).split('+')) {
            QStringList vlist; for (const QString& v : term.split('/')) vlist << (v.trimmed() + " >= 1");
            parts << (vlist.size() > 1 ? "(" + vlist.join(" || ") + ")" : vlist.first());
        }
        result += "(" + parts.join(" && ") + ")"; last = m.capturedEnd();
    }
    return result + condition.mid(last);
}

// ---------- 条件构建器树 ----------
struct TreeNode {
    bool single = false, isOr = false;
    std::unique_ptr<Expr> expr;
    int drawX = 0, pid = -1, seg = 0, effectiveX = 0;
    std::vector<TreeNode> children;
};
QString builderSingleText(const QVariantMap& node) {
    const QVariantList cards = node.value(QStringLiteral("cards")).toList();
    QStringList names, ops;
    for (int i = 0; i < cards.size(); ++i) {
        const QVariantMap c = cards.at(i).toMap();
        names << c.value(QStringLiteral("name")).toString();
        ops << (i == 0 ? QStringLiteral("+") : (c.value(QStringLiteral("operator")).toString().isEmpty() ? QStringLiteral("+") : c.value(QStringLiteral("operator")).toString()));
    }
    if (names.isEmpty()) throw ProbError(QStringLiteral("条件构建器中有未选择卡名的条件"));
    if (ops.contains("/")) {
        QStringList terms, current;
        for (int i = 0; i < names.size(); ++i) {
            if (i == 0 || ops.at(i) != "/") { if (!current.isEmpty()) terms << "(" + current.join(" || ") + ")"; current = QStringList{names.at(i)}; }
            else current << names.at(i);
        }
        if (!current.isEmpty()) terms << "(" + current.join(" || ") + ")";
        return "(" + terms.join(" && ") + ")";
    }
    QString cardsText;
    for (int i = 0; i < names.size(); ++i) cardsText += (i == 0 ? QString() : " " + ops.at(i) + " ") + names.at(i);
    static const QMap<QString, QString> symbols{{"gt", ">"}, {"eq", "=="}, {"lt", "<"}, {"neq", "!="}, {"gte", ">="}, {"lte", "<="}};
    const QString sym0 = node.value(QStringLiteral("symbol")).toString(); const QString sym = symbols.value(sym0, sym0.isEmpty() ? QStringLiteral("gt") : sym0); const QString num0 = node.value(QStringLiteral("num")).toString(); return "(" + cardsText + ") " + sym + " " + (num0.isEmpty() ? QStringLiteral("0") : num0);
}
QString replaceNames(QString text, const QStringList& sortedNames, const QMap<QString, QString>& map) { for (const QString& n : sortedNames) text.replace(n, map.value(n)); return text; }
QString builderText(const QVariantMap& node) {
    const QString type0 = node.value(QStringLiteral("type")).toString();
    const QString type = type0.isEmpty() ? QStringLiteral("and") : type0;
    if (type == "single") return builderSingleText(node);
    QStringList parts;
    for (const QVariant& child : node.value(QStringLiteral("children")).toList()) {
        const QString text = builderText(child.toMap());
        if (!text.isEmpty()) parts << text;
    }
    if (parts.isEmpty()) return QString();
    if (parts.size() == 1) return parts.first();
    return "(" + parts.join(type == "or" ? QStringLiteral(" || ") : QStringLiteral(" && ")) + ")";
}
TreeNode buildTree(const QVariantMap& raw, const QStringList& sortedNames, const QMap<QString, QString>& map, int& nextPid) {
    TreeNode node; node.pid = nextPid++;
    const QString type0 = raw.value(QStringLiteral("type")).toString(); const QString type = type0.isEmpty() ? QStringLiteral("and") : type0;
    if (type == "single") { node.single = true; node.expr = ExprParser(replaceNames(builderSingleText(raw), sortedNames, map), 52).parse(); }
    else {
        node.isOr = type == "or"; node.drawX = raw.value(QStringLiteral("drawX")).toInt();
        for (const QVariant& ch : raw.value(QStringLiteral("children")).toList()) node.children.push_back(buildTree(ch.toMap(), sortedNames, map, nextPid));
    }
    return node;
}
void collectSingles(TreeNode& node, int inheritedX, std::vector<TreeNode*>& singles, std::set<int>& xSet) {
    if (node.single) { node.effectiveX = inheritedX; singles.push_back(&node); if (inheritedX > 0) xSet.insert(inheritedX); return; }
    const int x = node.drawX > 0 ? node.drawX : inheritedX;
    for (auto& ch : node.children) collectSingles(ch, x, singles, xSet);
}
struct Prepared {
    QString expression;
    std::unique_ptr<Expr> expr;
    std::unique_ptr<TreeNode> tree;
    bool hasDraw = false;
    int nodeCount = 0;
    std::vector<int> xSet, segs;
};
Prepared prepareCondition(const Deck& deck, const QString& condition, const QVariantMap& builderTree) {
    Prepared p;
    QStringList sorted = deck.names; sorted.removeAll(QString()); sorted.erase(std::unique(sorted.begin(), sorted.end()), sorted.end());
    std::sort(sorted.begin(), sorted.end(), [](const QString& a, const QString& b){ return a.size() > b.size(); });
    QMap<QString, QString> map; for (int i = 0; i < deck.names.size(); ++i) if (!deck.names[i].isEmpty()) map.insert(deck.names[i], varName(i));
    if (!builderTree.isEmpty()) {
        int pid = 0; p.tree = std::make_unique<TreeNode>(buildTree(builderTree, sorted, map, pid)); p.nodeCount = pid;
        std::vector<TreeNode*> singles; std::set<int> xSet; collectSingles(*p.tree, 0, singles, xSet);
        p.xSet.assign(xSet.begin(), xSet.end());
        int prev = 0; for (int x : p.xSet) { p.segs.push_back(x - prev); prev = x; }
        for (TreeNode* s : singles) if (s->effectiveX > 0) s->seg = int(std::find(p.xSet.begin(), p.xSet.end(), s->effectiveX) - p.xSet.begin()) + 1; else s->seg = 0;
        std::function<void(const TreeNode&)> scan = [&](const TreeNode& n) { if (n.single) return; if (n.drawX > 0) p.hasDraw = true; for (const auto& c : n.children) scan(c); };
        scan(*p.tree);
        p.expression = replaceNames(builderText(builderTree), sorted, map);
    } else {
        QString text = condition.trimmed(); if (text.isEmpty()) throw ProbError(QStringLiteral("请输入逻辑判断条件"));
        text = expandCombo(replaceNames(text, sorted, map)); p.expression = text; p.expr = ExprParser(text, 52).parse();
    }
    return p;
}
bool evalNode(const TreeNode& node, const std::vector<int*>& V) {
    if (node.single) return evalCond(*node.expr, V.at(size_t(node.seg)));
    if (node.isOr) { for (const auto& ch : node.children) if (evalNode(ch, V)) return true; return false; }
    for (const auto& ch : node.children) if (!evalNode(ch, V)) return false;
    return true;
}
template <class W>
bool evalTrack(const TreeNode& node, const std::vector<int*>& V, std::vector<W>& nodeValid, const W& w) {
    bool r;
    if (node.single) r = evalCond(*node.expr, V.at(size_t(node.seg)));
    else if (node.isOr) { r = false; for (const auto& ch : node.children) { if (evalTrack(ch, V, nodeValid, w)) r = true; } }
    else { r = true; for (const auto& ch : node.children) { if (!evalTrack(ch, V, nodeValid, w)) r = false; } }
    if (r && node.pid >= 0 && node.pid < int(nodeValid.size())) nodeValid[size_t(node.pid)] += w;
    return r;
}

// ---------- 壶救援（就地修改 hand 并在返回前还原） ----------
long double prosperityRescue(const Deck& deck, int draws, int X, CombCache& comb, std::vector<int>& hand, const std::function<bool()>& eval) {
    const int R = deck.total - draws; const int Xp = std::min(X, R); if (Xp <= 0) return 0;
    int g = 0;
    for (int t = 0; t < deck.counts.size(); ++t) {
        const int rem = deck.counts[size_t(t)] - hand[size_t(t)]; if (rem <= 0) continue;
        ++hand[size_t(t)]; if (eval()) g += rem; --hand[size_t(t)];
    }
    if (g == 0) return 0;
    return 1.0L - comb.get(R - g, Xp).toLongDouble() / comb.get(R, Xp).toLongDouble();
}
long double desiresRescue(const Deck& deck, int draws, int maxTimes, int qSlot, CombCache& comb, std::vector<int>& hand, const std::function<bool()>& eval) {
    const int R = deck.total - draws; const int k = std::min({hand[size_t(qSlot)], maxTimes, R / 12}); if (k <= 0) return 0;
    const int drawN = 2 * k; const int m = int(deck.counts.size());
    std::vector<int> rem(size_t(m), 0); for (int t = 0; t < m; ++t) rem[size_t(t)] = deck.counts[size_t(t)] - hand[size_t(t)];
    long double good = 0;
    std::function<void(int, int, long double)> rec = [&](int i, int remaining, long double w) {
        if (i == m) { if (remaining != 0) return; if (eval()) good += w; return; }
        const int mx = std::min(rem[size_t(i)], remaining);
        for (int c = 0; c <= mx; ++c) {
            hand[size_t(i)] += c; rec(i + 1, remaining - c, w * comb.get(rem[size_t(i)], c).toLongDouble()); hand[size_t(i)] -= c;
        }
    };
    rec(0, drawN, 1.0L);
    return good / comb.get(R, drawN).toLongDouble();
}

struct PotParams { int jSlot = -1, X = 0, qSlot = -1, qTimes = 0; };
PotParams readPots(const Deck& deck, int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot) {
    PotParams p;
    if ((prosperityX == 3 || prosperityX == 6) && prosperitySlot >= 0 && prosperitySlot < int(deck.counts.size()) && deck.counts[size_t(prosperitySlot)] > 0) {
        if (deck.counts[size_t(prosperitySlot)] > 1) throw ProbError(QStringLiteral("金谦壶在卡组中只能存在1张！"));
        p.jSlot = prosperitySlot; p.X = prosperityX;
    }
    if (desiresTimes >= 1 && desiresTimes <= 3 && desiresSlot >= 0 && desiresSlot < int(deck.counts.size()) && deck.counts[size_t(desiresSlot)] > 0) {
        if (deck.counts[size_t(desiresSlot)] > 3) throw ProbError(QStringLiteral("强贪壶在卡组中最多存在3张！"));
        p.qSlot = desiresSlot; p.qTimes = desiresTimes;
    }
    return p;
}

struct ProgressState {
    const std::atomic<bool>& cancelled; const ProgressFn& progress;
    int last = -1; long long counter = 0;
    void tick(int percent) { const int bucket = percent / 2; if (bucket != last) { last = bucket; if (progress) progress(percent); } }
    void check() { if (cancelled.load()) throw ProbError(QStringLiteral("已取消")); if ((++counter & 0x3FF) == 0) tick(int((counter >> 10) % 99)); }
};
QString methodLabel(const QString& base, const Prepared& prep, const PotParams& pots) {
    QStringList parts;
    if (prep.hasDraw) parts << QStringLiteral("条件组抽卡");
    if (pots.jSlot >= 0) parts << QStringLiteral("金谦翻%1").arg(pots.X);
    if (pots.qSlot >= 0) parts << (pots.qTimes > 1 ? QStringLiteral("强贪x%1").arg(pots.qTimes) : QStringLiteral("强贪"));
    return parts.isEmpty() ? base : base + "(" + parts.join("+") + ")";
}
QVariantMap makeResult(double percent, const QString& validText, const QString& totalText, const QString& method, const QVariantList& nodeProbs) {
    return QVariantMap{{"ok", true}, {"probability", percent}, {"probabilityText", QString::number(percent, 'f', 20) + "%"},
        {"valid", validText}, {"total", totalText}, {"method", method}, {"nodeProbs", nodeProbs}, {"elapsedMs", 0}};
}

// ---------- 精确计算（纯表达式） ----------
QVariantMap exactPlain(const Deck& deck, int draws, const Prepared& prep, const PotParams& pots, const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    CombCache comb; const int m = int(deck.counts.size());
    std::vector<int> counts(size_t(m), 0);
    BigUInt valid(0), total(0); long double validFrac = 0;
    ProgressState state{cancelled, progress, -1, 0};
    std::function<void(int, int, BigUInt)> rec;
    rec = [&](int index, int remaining, BigUInt w) {
        if (index == m) {
            if (remaining != 0) return;
            total += w;
            if (evalCond(*prep.expr, counts.data())) { valid += w; return; }
            const auto eval = [&] { return evalCond(*prep.expr, counts.data()); };
            long double pJq = 0, pQg = 0;
            if (pots.jSlot >= 0 && counts[size_t(pots.jSlot)] == 1) pJq = prosperityRescue(deck, draws, pots.X, comb, counts, eval);
            if (pots.qSlot >= 0 && counts[size_t(pots.qSlot)] >= 1) pQg = desiresRescue(deck, draws, pots.qTimes, pots.qSlot, comb, counts, eval);
            if (pJq > 0 || pQg > 0) validFrac += w.toLongDouble() * (1.0L - (1.0L - pJq) * (1.0L - pQg));
            return;
        }
        state.check(); state.tick(int(100.0 * index / m));
        const int mx = std::min(deck.counts[size_t(index)], remaining);
        for (int k = 0; k <= mx; ++k) { counts[size_t(index)] = k; rec(index + 1, remaining - k, BigUInt::multiply(w, comb.get(deck.counts[size_t(index)], k))); }
        counts[size_t(index)] = 0;
    };
    rec(0, draws, BigUInt(1));
    if (progress) progress(100);
    if (total.isZero()) throw ProbError(QStringLiteral("无解（起手数与卡组构成不匹配）"));
    const long double validValue = valid.toLongDouble() + validFrac;
    const double percent = double(validValue / total.toLongDouble()) * 100.0;
    const QString validText = validFrac > 0.0000001L ? QString::number(double(validValue), 'f', 4) : QString::fromStdString(valid.toString());
    return makeResult(percent, validText, QString::fromStdString(total.toString()), methodLabel(QStringLiteral("精确计算"), prep, pots), {});
}

// ---------- 精确计算（条件树，含本组额外抽 X 张） ----------
QVariantMap exactTree(const Deck& deck, int draws, const Prepared& prep, const PotParams& pots, const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    CombCache comb; const int m = int(deck.counts.size()); const int K = int(prep.segs.size());
    std::vector<BigUInt> nodeValid(size_t(prep.nodeCount), BigUInt(0));
    BigUInt valid(0), total(0); long double validFrac = 0;
    std::vector<std::vector<int>> V(size_t(K + 1), std::vector<int>(size_t(m), 0));
    std::vector<int*> Vp; for (auto& v : V) Vp.push_back(v.data());
    std::vector<int> handComp(size_t(m), 0), segComp(size_t(m), 0);
    ProgressState state{cancelled, progress, -1, 0};
    const auto finish = [&](const BigUInt& w) {
        total += w;
        if (evalTrack(*prep.tree, Vp, nodeValid, w)) { valid += w; return; }
        const auto eval = [&] { return evalNode(*prep.tree, Vp); };
        long double pJq = 0, pQg = 0;
        if (pots.jSlot >= 0 && V[0][size_t(pots.jSlot)] == 1) pJq = prosperityRescue(deck, draws, pots.X, comb, V[0], eval);
        if (pots.qSlot >= 0 && V[0][size_t(pots.qSlot)] >= 1) pQg = desiresRescue(deck, draws, pots.qTimes, pots.qSlot, comb, V[0], eval);
        if (pJq > 0 || pQg > 0) validFrac += w.toLongDouble() * (1.0L - (1.0L - pJq) * (1.0L - pQg));
    };
    std::function<void(int, const std::vector<int>&, BigUInt)> seg;
    seg = [&](int j, const std::vector<int>& rem, BigUInt w) {
        if (j > K) { finish(w); return; }
        const int d = prep.segs[size_t(j - 1)];
        std::function<void(int, int, BigUInt)> pick;
        pick = [&](int i, int remaining, BigUInt w2) {
            if (i == m) {
                if (remaining != 0) return;
                state.check();
                std::vector<int> rem2(size_t(m), 0);
                for (int t = 0; t < m; ++t) { V[size_t(j)][size_t(t)] = V[size_t(j - 1)][size_t(t)] + segComp[size_t(t)]; rem2[size_t(t)] = rem[size_t(t)] - segComp[size_t(t)]; }
                seg(j + 1, rem2, w2); return;
            }
            const int mx = std::min(rem[size_t(i)], remaining);
            for (int k = 0; k <= mx; ++k) { segComp[size_t(i)] = k; pick(i + 1, remaining - k, BigUInt::multiply(w2, comb.get(rem[size_t(i)], k))); }
            segComp[size_t(i)] = 0;
        };
        pick(0, d, w);
    };
    std::function<void(int, int, BigUInt)> enumC0;
    enumC0 = [&](int i, int remaining, BigUInt w0) {
        if (i == m) {
            if (remaining != 0) return;
            for (int t = 0; t < m; ++t) V[0][size_t(t)] = handComp[size_t(t)];
            if (K == 0) { finish(w0); return; }
            std::vector<int> rem0(size_t(m), 0); for (int t = 0; t < m; ++t) rem0[size_t(t)] = deck.counts[size_t(t)] - V[0][size_t(t)];
            seg(1, rem0, w0); return;
        }
        state.check(); state.tick(int(100.0 * i / m));
        const int mx = std::min(deck.counts[size_t(i)], remaining);
        for (int k = 0; k <= mx; ++k) { handComp[size_t(i)] = k; enumC0(i + 1, remaining - k, BigUInt::multiply(w0, comb.get(deck.counts[size_t(i)], k))); }
        handComp[size_t(i)] = 0;
    };
    enumC0(0, draws, BigUInt(1));
    if (progress) progress(100);
    if (total.isZero()) throw ProbError(QStringLiteral("无解（起手数与卡组构成不匹配）"));
    const long double validValue = valid.toLongDouble() + validFrac;
    const double percent = double(validValue / total.toLongDouble()) * 100.0;
    QVariantList nodeProbs;
    for (const auto& v : nodeValid) nodeProbs.append(double(v.toLongDouble() / total.toLongDouble()) * 100.0);
    if (!nodeProbs.isEmpty()) nodeProbs[0] = percent;
    const QString validText = validFrac > 0.0000001L ? QString::number(double(validValue), 'f', 4) : QString::fromStdString(valid.toString());
    return makeResult(percent, validText, QString::fromStdString(total.toString()), methodLabel(QStringLiteral("精确计算"), prep, pots), nodeProbs);
}

// ---------- 蒙特卡洛 ----------
QVariantMap monteCarlo(const Deck& deck, int draws, const Prepared& prep, const PotParams& pots, int simulations, const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    if (simulations < 1) simulations = 1000000;
    const int m = int(deck.counts.size());
    std::vector<int> base; base.reserve(size_t(std::max(0, deck.total)));
    for (int i = 0; i < m; ++i) for (int k = 0; k < deck.counts[size_t(i)]; ++k) base.push_back(i);
    if (base.empty()) throw ProbError(QStringLiteral("卡组中至少要有1张卡！"));
    std::mt19937_64 rng(0x5EED1234ULL);
    long long valid = 0;
    const int K = int(prep.segs.size());
    std::vector<std::vector<int>> V(size_t(K + 1), std::vector<int>(size_t(m), 0));
    std::vector<int*> Vp; for (auto& v : V) Vp.push_back(v.data());
    std::vector<long long> nodeValid(size_t(prep.nodeCount), 0);
    const int X = std::min(pots.X, deck.total - draws);
    std::vector<int> points; points.push_back(draws); for (int x : prep.xSet) points.push_back(draws + x);
    const int lastPoint = points.back();
    for (int iter = 0; iter < simulations; ++iter) {
        if ((iter & 0x3FF) == 0) { if (cancelled.load()) throw ProbError(QStringLiteral("已取消")); if (progress) progress(int(100LL * iter / simulations)); }
        std::shuffle(base.begin(), base.end(), rng);
        if (prep.tree) {
            std::vector<int> cur(size_t(m), 0); size_t point = 0;
            for (int t = 0; t < lastPoint && t < int(base.size()); ++t) {
                ++cur[size_t(base[size_t(t)])];
                if (t + 1 == points[point]) { V[point] = cur; ++point; }
            }
            if (evalTrack(*prep.tree, Vp, nodeValid, 1LL)) { ++valid; continue; }
            bool rescued = false;
            if (pots.jSlot >= 0 && V[0][size_t(pots.jSlot)] == 1) {
                for (int k = 0; k < X && !rescued; ++k) {
                    const int card = base[size_t(draws + k)]; ++V[0][size_t(card)];
                    if (evalNode(*prep.tree, Vp)) rescued = true;
                    --V[0][size_t(card)];
                }
            }
            if (!rescued && pots.qSlot >= 0 && V[0][size_t(pots.qSlot)] >= 1) {
                const int kMax = std::min({V[0][size_t(pots.qSlot)], pots.qTimes, (deck.total - draws) / 12});
                for (int i = 0; i < kMax; ++i) { ++V[0][size_t(base[size_t(draws + 12 * i + 10)])]; ++V[0][size_t(base[size_t(draws + 12 * i + 11)])]; }
                if (evalNode(*prep.tree, Vp)) rescued = true;
                for (int i = 0; i < kMax; ++i) { --V[0][size_t(base[size_t(draws + 12 * i + 10)])]; --V[0][size_t(base[size_t(draws + 12 * i + 11)])]; }
            }
            if (rescued) ++valid;
        } else {
            std::vector<int> full(size_t(m), 0);
            for (int t = 0; t < draws && t < int(base.size()); ++t) ++full[size_t(base[size_t(t)])];
            if (evalCond(*prep.expr, full.data())) { ++valid; continue; }
            bool rescued = false;
            if (pots.jSlot >= 0 && full[size_t(pots.jSlot)] == 1) {
                for (int k = 0; k < X && !rescued; ++k) {
                    const int card = base[size_t(draws + k)]; ++full[size_t(card)];
                    if (evalCond(*prep.expr, full.data())) rescued = true;
                    --full[size_t(card)];
                }
            }
            if (!rescued && pots.qSlot >= 0 && full[size_t(pots.qSlot)] >= 1) {
                const int kMax = std::min({full[size_t(pots.qSlot)], pots.qTimes, (deck.total - draws) / 12});
                for (int i = 0; i < kMax; ++i) { ++full[size_t(base[size_t(draws + 12 * i + 10)])]; ++full[size_t(base[size_t(draws + 12 * i + 11)])]; }
                if (evalCond(*prep.expr, full.data())) rescued = true;
                for (int i = 0; i < kMax; ++i) { --full[size_t(base[size_t(draws + 12 * i + 10)])]; --full[size_t(base[size_t(draws + 12 * i + 11)])]; }
            }
            if (rescued) ++valid;
        }
    }
    if (progress) progress(100);
    const double percent = double(valid) / simulations * 100.0;
    QVariantList nodeProbs;
    if (prep.tree) { for (long long v : nodeValid) nodeProbs.append(double(v) / simulations * 100.0); if (!nodeProbs.isEmpty()) nodeProbs[0] = percent; }
    return makeResult(percent, QString::number(valid), QString::number(simulations), methodLabel(QStringLiteral("Montecarlo模拟"), prep, pots), nodeProbs);
}

// ---------- 通用概率 ----------
long double atLeastOne(int N, int n, int d, CombCache& comb) {
    if (n <= 0 || d <= 0 || N <= 0) return 0;
    if (N - n < d) return 1.0L;
    return 1.0L - comb.get(N - n, d).toLongDouble() / comb.get(N, d).toLongDouble();
}
long double exactProbByCounts(const std::vector<int>& cardCounts, int draws, const std::function<bool(const int*)>& fn) {
    CombCache comb; const int m = int(cardCounts.size());
    std::vector<int> counts(size_t(m), 0);
    std::vector<int> suffix(size_t(m + 1), 0);
    for (int i = m - 1; i >= 0; --i) suffix[size_t(i)] = suffix[size_t(i + 1)] + cardCounts[size_t(i)];
    long double valid = 0;
    std::function<void(int, int, long double)> rec = [&](int i, int remaining, long double w) {
        if (remaining > suffix[size_t(i)] || remaining < 0) return;
        if (i == m) { if (remaining == 0 && fn(counts.data())) valid += w; return; }
        const int mx = std::min(cardCounts[size_t(i)], remaining);
        for (int k = 0; k <= mx; ++k) { counts[size_t(i)] = k; rec(i + 1, remaining - k, w * comb.get(cardCounts[size_t(i)], k).toLongDouble()); }
        counts[size_t(i)] = 0;
    };
    rec(0, draws, 1.0L);
    return valid / comb.get(suffix[0], draws).toLongDouble();
}

void validateMain(const Deck& deck, int draws) {
    if (draws <= 0) throw ProbError(QStringLiteral("抽卡数必须大于0！"));
    if (deck.total <= 0) throw ProbError(QStringLiteral("卡组中至少要有1张卡！"));
    if (draws > deck.total) throw ProbError(QStringLiteral("抽卡数不能超过卡组总数！"));
    if (deck.names.size() > 52) throw ProbError(QStringLiteral("卡位最多 52 个"));
}

} // anonymous namespace

QVariantMap exactCalculate(const QVariantList& slotList, int draws, const QString& condition, const QVariantMap& builderTree,
    int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot, const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    const Deck deck = sidera::probability::readSlots(slotList);
    validateMain(deck, draws);
    const Prepared prep = prepareCondition(deck, condition, builderTree);
    if (prep.tree && prep.hasDraw) {
        const int maxDrawX = prep.xSet.empty() ? 0 : prep.xSet.back();
        if (draws + maxDrawX > deck.total) throw ProbError(QStringLiteral("起手牌数(%1)+条件组最大额外抽卡(%2)不能超过卡组总数(%3)！").arg(draws).arg(maxDrawX).arg(deck.total));
    }
    const PotParams pots = readPots(deck, prosperityX, prosperitySlot, desiresTimes, desiresSlot);
    if (prep.tree) return exactTree(deck, draws, prep, pots, cancelled, progress);
    return exactPlain(deck, draws, prep, pots, cancelled, progress);
}

QVariantMap monteCarloCalculate(const QVariantList& slotList, int draws, const QString& condition, const QVariantMap& builderTree,
    int prosperityX, int prosperitySlot, int desiresTimes, int desiresSlot, int simulations, const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    const Deck deck = sidera::probability::readSlots(slotList);
    validateMain(deck, draws);
    const Prepared prep = prepareCondition(deck, condition, builderTree);
    if (prep.tree && prep.hasDraw) {
        const int maxDrawX = prep.xSet.empty() ? 0 : prep.xSet.back();
        if (draws + maxDrawX > deck.total) throw ProbError(QStringLiteral("起手牌数(%1)+条件组最大额外抽卡(%2)不能超过卡组总数(%3)！").arg(draws).arg(maxDrawX).arg(deck.total));
    }
    const PotParams pots = readPots(deck, prosperityX, prosperitySlot, desiresTimes, desiresSlot);
    return monteCarlo(deck, draws, prep, pots, simulations, cancelled, progress);
}

QVariantMap flipCalculate(int total, int countA, int countB, int draws, int flipX) {
    if (total < 1 || countA < 0 || countB < 0 || draws < 2 || !(flipX == 3 || flipX == 6)) throw ProbError(QStringLiteral("输入不合法"));
    if (countA + countB + 1 > total) throw ProbError(QStringLiteral("卡A+卡B+金满壶的数量超过了卡组总数！"));
    if (draws > total) throw ProbError(QStringLiteral("起手数不能超过卡组总数！"));
    CombCache comb;
    const int nF = total - countA - countB - 1; const int R = total - draws; const int Xp = std::min(flipX, R);
    long double den = 0, num = 0;
    const long double totalHands = comb.get(total, draws).toLongDouble();
    for (int a = 1; a <= std::min(countA, draws - 1); ++a) {
        for (int b = 0; b <= std::min(countB, draws - 1 - a); ++b) {
            const int f = draws - 1 - a - b; if (f > nF) continue;
            const long double w = comb.get(countA, a).toLongDouble() * comb.get(countB, b).toLongDouble() * comb.get(nF, f).toLongDouble();
            den += w;
            const int bRem = countB - b;
            long double pFlip = 0;
            if (bRem > 0 && Xp > 0) pFlip = 1.0L - comb.get(R - bRem, Xp).toLongDouble() / comb.get(R, Xp).toLongDouble();
            num += w * pFlip;
        }
    }
    QVariantMap out;
    if (den == 0) { out["possible"] = false; out["conditionalText"] = QStringLiteral("前提不可能（起手无法含A+壶）"); out["setupText"] = "0%"; out["jointText"] = "0%"; out["conditional"] = 0.0; out["setup"] = 0.0; out["joint"] = 0.0; return out; }
    const long double conditional = num / den; const long double setup = den / totalHands; const long double joint = conditional * setup;
    out["possible"] = true; out["conditional"] = double(conditional); out["setup"] = double(setup); out["joint"] = double(joint);
    out["conditionalText"] = QString::number(double(conditional) * 100.0, 'f', 6) + "%";
    out["setupText"] = QString::number(double(setup) * 100.0, 'f', 6) + "%";
    out["jointText"] = QString::number(double(joint) * 100.0, 'f', 6) + "%";
    return out;
}

QVariantMap rateSingle(int total, int draws, double targetPercent) {
    if (!(total >= 1) || !(draws >= 1) || draws > total || !(targetPercent > 0 && targetPercent <= 100)) throw ProbError(QStringLiteral("输入不合法：请检查卡组总数/起手数/目标概率"));
    CombCache comb; const int maxN = std::min(15, total);
    QVariantList series; std::vector<double> pts;
    for (int n = 0; n <= maxN; ++n) {
        const double v = double(atLeastOne(total, n, draws, comb)) * 100.0; pts.push_back(v);
        series.append(QVariantMap{{"label", QStringLiteral("%1张").arg(n)}, {"n", n}, {"percent", v}});
    }
    int solved = -1; for (int n = 1; n <= maxN; ++n) if (pts[size_t(n)] >= targetPercent) { solved = n; break; }
    const auto fmt = [](double v) { return QString::number(v, 'f', 2) + "%"; };
    QString text;
    if (solved > 0) text = QStringLiteral("投入 %1 张即可达到 %2%（此时上手率 %3%4）。").arg(solved).arg(targetPercent).arg(fmt(pts[size_t(solved)])).arg(solved > 1 ? QStringLiteral("，%1 张时为 %2").arg(solved - 1).arg(fmt(pts[size_t(solved - 1)])) : QString());
    else text = QStringLiteral("投入 %1 张上手率仅 %2，无法达到 %3%（请降低目标概率或调整卡组总数/起手数）。").arg(maxN).arg(fmt(pts[size_t(maxN)])).arg(targetPercent);
    return QVariantMap{{"ok", true}, {"series", series}, {"solved", solved}, {"target", targetPercent}, {"text", text}, {"label", QStringLiteral("上手率 P(≥1)")}, {"maxN", maxN}};
}

QVariantMap rateCombo(const QVariantList& rowsIn, int total, int draws, double targetPercent, bool linked, int targetRow) {
    struct Row { QString op, name; int base = 0; };
    std::vector<Row> rows;
    for (const QVariant& v : rowsIn) { const QVariantMap m = v.toMap(); Row r; r.op = m.value(QStringLiteral("op")).toString(); r.name = m.value(QStringLiteral("name")).toString().trimmed(); r.base = m.value(QStringLiteral("base")).toInt(); rows.push_back(r); }
    if (rows.empty()) throw ProbError(QStringLiteral("请至少添加一行组合卡"));
    for (const auto& r : rows) if (r.name.isEmpty()) throw ProbError(QStringLiteral("存在未选择卡名的组合行"));
    for (const auto& r : rows) if (r.base < 0 || r.base > 15) throw ProbError(QStringLiteral("基准数量需在 0-15 之间"));
    QSet<QString> seen; for (const auto& r : rows) { if (seen.contains(r.name)) throw ProbError(QStringLiteral("组合中存在重复卡名：%1").arg(r.name)); seen.insert(r.name); }
    if (!(total >= 1) || !(draws >= 1) || draws > total || !(targetPercent > 0 && targetPercent <= 100)) throw ProbError(QStringLiteral("输入不合法：请检查卡组总数/起手数/目标概率"));
    if (targetRow < 0 || targetRow >= int(rows.size())) targetRow = 0;
    std::vector<std::vector<int>> groups;
    for (size_t i = 0; i < rows.size(); ++i) { if (i == 0 || rows[i].op != "/") groups.push_back({int(i)}); else groups.back().push_back(int(i)); }
    const int rowCount = int(rows.size());
    const auto fn = [&](const int* counts) {
        for (const auto& g : groups) { bool ok = false; for (int idx : g) if (counts[idx] >= 1) { ok = true; break; } if (!ok) return false; }
        return true;
    };
    QStringList comboText; for (size_t i = 0; i < rows.size(); ++i) comboText << (i == 0 ? QString() : rows[i].op) + rows[i].name;
    const QString combo = comboText.join(""); const QString axisDesc = linked ? QStringLiteral("各 n 张") : QStringLiteral("「%1」数量变动").arg(rows[size_t(targetRow)].name);
    constexpr int maxN = 15;
    QVariantList series; std::vector<double> pts; std::vector<int> ns; bool truncated = false;
    for (int n = (linked ? 1 : 0); n <= maxN; ++n) {
        std::vector<int> counts(size_t(rowCount + 1), 0);
        for (int i = 0; i < rowCount; ++i) counts[size_t(i)] = linked ? n : (i == targetRow ? n : rows[size_t(i)].base);
        int sum = 0; for (int i = 0; i < rowCount; ++i) sum += counts[size_t(i)];
        if (sum > total) { truncated = true; continue; }
        counts[size_t(rowCount)] = total - sum;
        const double pct = std::round(double(exactProbByCounts(counts, draws, fn)) * 10000.0) / 100.0;
        ns.push_back(n); pts.push_back(pct); series.append(QVariantMap{{"label", QStringLiteral("%1张").arg(n)}, {"n", n}, {"percent", pct}});
    }
    if (pts.empty()) throw ProbError(QStringLiteral("所有数量配置都超过卡组总数，无法分析"));
    int solvedIdx = -1; for (size_t i = 0; i < pts.size(); ++i) if (ns[i] >= 1 && pts[i] >= targetPercent) { solvedIdx = int(i); break; }
    QString extra;
    if (rows.size() == 1) extra += QStringLiteral("（仅一行，等同单卡分析）");
    if (solvedIdx >= 0 && ns[size_t(solvedIdx)] > 3) extra += QStringLiteral("（注意：超过同名卡 3 张上限，仅数学参考）");
    if (truncated) extra += QStringLiteral("（部分轴点因超出卡组总数已截断）");
    QString text;
    if (solvedIdx >= 0) text = QStringLiteral("组合「%1」（%2）投入 %3 张即可达到 %4%（此时上手率 %5%6）。%7").arg(combo, axisDesc).arg(ns[size_t(solvedIdx)]).arg(targetPercent)
        .arg(QString::number(pts[size_t(solvedIdx)], 'f', 2)).arg(solvedIdx > 0 && ns[size_t(solvedIdx)] > 1 ? QStringLiteral("，%1 张时为 %2").arg(ns[size_t(solvedIdx - 1)]).arg(QString::number(pts[size_t(solvedIdx - 1)], 'f', 2)) : QString()).arg(extra);
    else text = QStringLiteral("组合「%1」（%2）投入 %3 张上手率仅 %4%，无法达到 %5%。%6").arg(combo, axisDesc).arg(ns.back()).arg(QString::number(pts.back(), 'f', 2)).arg(targetPercent).arg(extra);
    return QVariantMap{{"ok", true}, {"series", series}, {"solved", solvedIdx >= 0 ? ns[size_t(solvedIdx)] : -1}, {"target", targetPercent}, {"text", text}, {"truncated", truncated}, {"axisDesc", axisDesc}, {"label", combo + "（" + axisDesc + "）"}};
}

QVariantMap sideCompare(const QVariantList& mainSlots, const QVariantList& sideSlots, const QString& condition,
    int draws, const QString& swapInName, int swapInCount, const QString& swapOutName, int swapOutCount) {
    const Deck original = readSlots(mainSlots);
    if (original.total < 1) throw ProbError(QStringLiteral("主卡组为空！"));
    if (!(draws >= 1) || draws > original.total) throw ProbError(QStringLiteral("起手数不合法！"));
    const Deck side = readSlots(sideSlots);
    int sideTotal = 0; for (size_t i = 0; i < side.names.size(); ++i) if (!side.names[i].isEmpty()) sideTotal += side.counts[i];
    if (sideTotal > 15) throw ProbError(QStringLiteral("备牌共 %1 张，超过 15 张上限！").arg(sideTotal));
    if (swapInName.isEmpty() || swapOutName.isEmpty()) throw ProbError(QStringLiteral("请选择换入卡与换出卡！"));
    if (swapInName == swapOutName) throw ProbError(QStringLiteral("换入与换出不能是同一张卡！"));
    int inSide = 0; for (size_t i = 0; i < side.names.size(); ++i) if (side.names[i] == swapInName) inSide = side.counts[i];
    if (inSide < swapInCount || swapInCount < 1) throw ProbError(QStringLiteral("备牌中该卡数量不足！"));
    int outIdx = -1; for (size_t i = 0; i < original.names.size(); ++i) if (original.names[i] == swapOutName) { outIdx = int(i); break; }
    if (outIdx < 0 || original.counts[size_t(outIdx)] < swapOutCount || swapOutCount < 1) throw ProbError(QStringLiteral("主卡组中该卡数量不足！"));
    Deck sim = original; sim.counts[size_t(outIdx)] -= swapOutCount;
    int inIdx = -1; for (size_t i = 0; i < sim.names.size(); ++i) if (sim.names[i] == swapInName) { inIdx = int(i); break; }
    if (inIdx >= 0) sim.counts[size_t(inIdx)] += swapInCount; else { sim.names.append(swapInName); sim.counts.push_back(swapInCount); }
    if (sim.names.size() > 52) throw ProbError(QStringLiteral("卡位过多，无法分析"));
    QString text = condition.trimmed(); if (text.isEmpty()) throw ProbError(QStringLiteral("请输入逻辑判断条件"));
    QStringList allNames = original.names; for (const QString& n : sim.names) if (!n.isEmpty() && !allNames.contains(n)) allNames.append(n);
    QStringList sorted = allNames; std::sort(sorted.begin(), sorted.end(), [](const QString& a, const QString& b){ return a.size() > b.size(); });
    QMap<QString, QString> map; int next = 0;
    for (int i = 0; i < original.names.size(); ++i) if (!original.names[i].isEmpty()) map.insert(original.names[i], varName(next++));
    for (const QString& n : sim.names) if (!n.isEmpty() && !map.contains(n)) map.insert(n, varName(next++));
    text = expandCombo(replaceNames(text, sorted, map));
    ExprParser parser(text, 52); const auto expr = parser.parse();
    const auto fn = [&](const int* counts) { return evalCond(*expr, counts); };
    std::vector<int> beforeFull(size_t(next), 0), afterFull(size_t(next), 0);
    for (int i = 0; i < original.names.size(); ++i) if (!original.names[i].isEmpty()) {
        const int var = varIndex(map.value(original.names[i]));
        beforeFull[size_t(var)] = original.counts[size_t(i)];
        afterFull[size_t(var)] = original.counts[size_t(i)];
    }
    afterFull[size_t(varIndex(map.value(swapOutName)))] -= swapOutCount;
    afterFull[size_t(varIndex(map.value(swapInName)))] += swapInCount;
    const double pBefore = double(exactProbByCounts(beforeFull, draws, fn)) * 100.0;
    const double pAfter = double(exactProbByCounts(afterFull, draws, fn)) * 100.0;
    CombCache comb; QVariantList rows;
    QSet<QString> unionNames; for (const QString& n : original.names) if (!n.isEmpty()) unionNames.insert(n); unionNames.insert(swapInName);
    for (const QString& nm : unionNames) {
        int nB = 0, nA = 0;
        for (size_t i = 0; i < original.names.size(); ++i) if (original.names[i] == nm) nB = original.counts[i];
        for (size_t i = 0; i < sim.names.size(); ++i) if (sim.names[i] == nm) nA = sim.counts[i];
        const double rB = double(atLeastOne(original.total, nB, draws, comb)) * 100.0;
        const double rA = double(atLeastOne(original.total, nA, draws, comb)) * 100.0;
        rows.append(QVariantMap{{"name", nm}, {"countBefore", nB}, {"countAfter", nA}, {"before", rB}, {"after", rA}, {"delta", rA - rB}});
    }
    return QVariantMap{{"ok", true}, {"before", pBefore}, {"after", pAfter}, {"delta", pAfter - pBefore}, {"rows", rows}};
}

QVariantMap previewCondition(const QVariantList& slotList, const QString& condition) {
    try {
        const Deck deck = sidera::probability::readSlots(slotList);
        const Prepared prep = prepareCondition(deck, condition, QVariantMap{});
        return QVariantMap{{"ok", true}, {"expression", prep.expression}};
    } catch (const ProbError& e) { return QVariantMap{{"ok", false}, {"error", e.message()}}; }
}

// ---------- 出线计算（瑞士轮蒙特卡洛） ----------
namespace {
struct CutParams { int X, Y, Z, H, L; double p; bool drawScores, collusion; };
struct FinalRec { long long n = 0, cut = 0, cutBye = 0; };
struct CutAcc {
    std::map<std::pair<int,int>, FinalRec> final;          // (W, D) -> 计数
    std::vector<std::map<std::pair<int,int>, long long>> round; // [r] (W, D) -> 计数
    std::map<int, long long> standing;
    long double cutScoreSum = 0;
};
struct Player { int id = 0, tier = 0, score = 0, W = 0, D = 0, L = 0, oppCount = 0, prevH2h = -1, h2h = -1; double omwSum = 0; bool bye = false, dropped = false; };

void cutSimOne(CutAcc& acc, const CutParams& P, std::mt19937_64& rng, std::uniform_real_distribution<double>& uni) {
    static const double WIN[3][3] = {{0.5, 0.45, 0.25}, {0.55, 0.5, 0.35}, {0.75, 0.65, 0.5}};
    const auto shuffle = [&](std::vector<int>& a) { for (int i = int(a.size()) - 1; i > 0; --i) { std::uniform_int_distribution<int> d(0, i); std::swap(a[size_t(i)], a[size_t(d(rng))]); } };
    std::vector<Player> players(size_t(P.X));
    {
        std::vector<int> tiers;
        for (int i = 0; i < P.H; ++i) tiers.push_back(2);
        for (int i = 0; i < P.L; ++i) tiers.push_back(0);
        while (int(tiers.size()) < P.X) tiers.push_back(1);
        shuffle(tiers);
        for (int i = 0; i < P.X; ++i) { players[size_t(i)].id = i; players[size_t(i)].tier = tiers[size_t(i)]; }
    }
    const auto rankCompare = [&](int ia, int ib) {
        const Player& a = players[size_t(ia)]; const Player& b = players[size_t(ib)];
        if (a.score != b.score) return a.score > b.score;
        if (a.prevH2h != -1 && a.prevH2h == b.id) return true;
        if (b.prevH2h != -1 && b.prevH2h == a.id) return false;
        const double omwA = a.oppCount ? a.omwSum / a.oppCount : 0.0;
        const double omwB = b.oppCount ? b.omwSum / b.oppCount : 0.0;
        return omwA > omwB;
    };
    const auto isSafe = [&](int pid) {
        const int S = players[size_t(pid)].score; int cnt = 0;
        for (const auto& q : players) if (q.id != pid && !q.dropped && q.score >= S - 2) ++cnt;
        return cnt < P.Z;
    };
    for (int r = 1; r <= P.Y; ++r) {
        std::vector<int> cur;
        for (const auto& pl : players) if (!pl.dropped) cur.push_back(pl.id);
        if (r == 3 && (P.X % 2 == 1)) {
            shuffle(cur);
            std::sort(cur.begin(), cur.end(), rankCompare);
            players[size_t(cur.back())].dropped = true;
            cur.pop_back();
        }
        std::map<int, std::vector<int>, std::greater<int>> groups;
        for (int pid : cur) groups[players[size_t(pid)].score].push_back(pid);
        std::vector<std::pair<int,int>> pairs;
        std::vector<int> leftovers;
        for (auto& entry : groups) {
            std::vector<int> pool = leftovers; pool.insert(pool.end(), entry.second.begin(), entry.second.end());
            leftovers.clear();
            shuffle(pool);
            // 原工具中的 opps 矩阵从未写入，重复对手检查实际不生效；此处保持同样的行为。
            for (size_t i = 0; i + 1 < pool.size(); i += 2) pairs.emplace_back(pool[i], pool[i + 1]);
            if (pool.size() % 2 == 1) leftovers.push_back(pool.back());
        }
        while (leftovers.size() >= 2) { const int a = leftovers.back(); leftovers.pop_back(); const int b = leftovers.back(); leftovers.pop_back(); pairs.emplace_back(a, b); }
        const int bye = leftovers.empty() ? -1 : leftovers.front();
        struct Res { int a, b, r; };
        std::vector<Res> results; results.reserve(pairs.size());
        const bool collusion = P.collusion && r == P.Y;
        for (const auto& ab : pairs) {
            const int a = ab.first, b = ab.second;
            int res;
            if (collusion && isSafe(a) && isSafe(b)) res = 2;
            else if (P.p > 0 && uni(rng) < P.p) res = 2;
            else if (players[size_t(a)].tier == players[size_t(b)].tier) res = uni(rng) < 0.5 ? 0 : 1;
            else {
                const bool hiIsA = players[size_t(a)].tier > players[size_t(b)].tier;
                const int hi = std::max(players[size_t(a)].tier, players[size_t(b)].tier);
                const int lo = std::min(players[size_t(a)].tier, players[size_t(b)].tier);
                const bool hiWin = uni(rng) < WIN[hi][lo];
                res = hiWin ? (hiIsA ? 0 : 1) : (hiIsA ? 1 : 0);
            }
            results.push_back({a, b, res});
        }
        for (const auto& rr : results) {
            Player& a = players[size_t(rr.a)]; Player& b = players[size_t(rr.b)];
            if (rr.r == 0) { ++a.W; a.score += 3; ++b.L; a.h2h = b.id; }
            else if (rr.r == 1) { ++b.W; b.score += 3; ++a.L; b.h2h = a.id; }
            else if (P.drawScores) { ++a.D; ++b.D; a.score += 1; b.score += 1; }
            else { ++a.L; ++b.L; }
        }
        if (bye >= 0) { Player& bp = players[size_t(bye)]; ++bp.W; bp.score += 3; bp.bye = true; }
        const int rMax = 3 * r;
        for (const auto& rr : results) {
            Player& a = players[size_t(rr.a)]; Player& b = players[size_t(rr.b)];
            a.omwSum += double(b.score) / rMax; ++a.oppCount;
            b.omwSum += double(a.score) / rMax; ++b.oppCount;
        }
        if (bye >= 0) ++players[size_t(bye)].oppCount;
        for (const auto& pl : players) if (!pl.dropped) {
            auto& bucket = acc.round[size_t(r)][{pl.W, pl.D}]; ++bucket;
        }
        for (auto& pl : players) { pl.prevH2h = pl.h2h; pl.h2h = -1; }
    }
    std::vector<int> order;
    for (const auto& pl : players) if (!pl.dropped) order.push_back(pl.id);
    shuffle(order);
    std::sort(order.begin(), order.end(), rankCompare);
    for (size_t i = 0; i < order.size(); ++i) {
        const Player& pl = players[size_t(order[size_t(i)])];
        auto& rec = acc.final[{pl.W, pl.D}];
        ++rec.n;
        if (int(i) < P.Z) { ++rec.cut; if (pl.bye) ++rec.cutBye; }
        ++acc.standing[pl.score];
    }
    if (!order.empty()) {
        const int idx = std::min(P.Z, int(order.size())) - 1;
        acc.cutScoreSum += players[size_t(order[size_t(idx)])].score;
    }
}

QVariantMap cutlineImpl(int playersX, int rounds, int cuts, double drawPercent, bool drawScores, int highPlayers, int lowPlayers, bool lastRoundDraw, bool precise,
    const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    if (playersX < 2) throw ProbError(QStringLiteral("人数 X 至少为 2"));
    if (rounds < 1) throw ProbError(QStringLiteral("轮次 Y 至少为 1"));
    if (cuts < 1 || cuts > playersX) throw ProbError(QStringLiteral("出线名额 Z 需满足 1 ≤ Z ≤ X"));
    if (highPlayers + lowPlayers > playersX) throw ProbError(QStringLiteral("高手数 + 低手数 不能超过总人数 X"));
    if (drawPercent < 0 || drawPercent > 100) throw ProbError(QStringLiteral("平局率需在 0-100 之间"));
    if (rounds > 60) throw ProbError(QStringLiteral("轮次过多"));
    const CutParams P{playersX, rounds, cuts, highPlayers, lowPlayers, drawPercent / 100.0, drawScores, lastRoundDraw};
    const int iterations = precise ? 100000 : 10000;
    std::mt19937_64 rng(0xC0FFEE1234ULL);
    std::uniform_real_distribution<double> uni(0.0, 1.0);
    CutAcc acc; acc.round.resize(size_t(rounds + 1));
    for (int it = 0; it < iterations; ++it) {
        if ((it & 0xFF) == 0) { if (cancelled.load()) throw ProbError(QStringLiteral("已取消")); if (progress) progress(int(100LL * it / iterations)); }
        cutSimOne(acc, P, rng, uni);
    }
    if (progress) progress(100);
    QVariantList finalRows;
    for (int w = rounds; w >= 0; --w) for (int d = 0; d + w <= rounds; ++d) {
        const int l = rounds - w - d;
        auto it = acc.final.find({w, d});
        const long long n = it == acc.final.end() ? 0 : it->second.n;
        const long long cut = it == acc.final.end() ? 0 : it->second.cut;
        const long long cutBye = it == acc.final.end() ? 0 : it->second.cutBye;
        const double avgN = double(n) / iterations, avgCut = double(cut) / iterations;
        const double rate = avgN > 0 ? avgCut / avgN : 0.0;
        finalRows.append(QVariantMap{{"w", w}, {"d", d}, {"l", l}, {"key", QStringLiteral("%1-%2-%3").arg(w).arg(d).arg(l)},
            {"avgN", avgN}, {"avgCut", avgCut}, {"rate", rate}, {"cutByeAvg", double(cutBye) / iterations}});
    }
    QVariantList traceRows;
    for (int r = 1; r <= rounds; ++r) {
        QVariantList items;
        double total = 0;
        for (int w = r; w >= 0; --w) for (int d = 0; d + w <= r; ++d) {
            auto it = acc.round[size_t(r)].find({w, d});
            if (it == acc.round[size_t(r)].end() || it->second == 0) continue;
            const double avg = double(it->second) / iterations;
            total += avg;
            items.append(QVariantMap{{"key", QStringLiteral("%1-%2-%3").arg(w).arg(d).arg(r - w - d)}, {"avg", avg}});
        }
        traceRows.append(QVariantMap{{"round", r}, {"total", total}, {"items", items}});
    }
    QVariantList standingRows;
    for (int s = 0; s <= 3 * rounds; ++s) {
        auto it = acc.standing.find(s); if (it == acc.standing.end()) continue;
        const double avg = double(it->second) / iterations;
        if (avg > 0) standingRows.append(QVariantMap{{"score", s}, {"avg", avg}});
    }
    double bestRate = -1; int bestW = -1, bestD = -1, bestL = -1; double bestRatePct = 0;
    for (int w = 0; w <= rounds; ++w) for (int d = 0; d + w <= rounds; ++d) {
        auto it = acc.final.find({w, d}); if (it == acc.final.end() || it->second.n == 0) continue;
        const double rate = double(it->second.cut) / double(it->second.n);
        if (rate >= 0.95) { if (bestW < 0 || w < bestW || (w == bestW && d > bestD)) { bestW = w; bestD = d; bestL = rounds - w - d; bestRate = rate; } }
    }
    if (bestW >= 0) bestRatePct = bestRate * 100.0;
    const int cutScore = acc.cutScoreSum / iterations;
    QString summary;
    if (bestW >= 0) summary = QStringLiteral("结论：战绩 %1-%2-%3 出线率 %4%，为出线率 ≥95% 中胜场最少（仅供参考，不替代全表）。").arg(bestW).arg(bestD).arg(bestL).arg(QString::number(bestRatePct, 'f', 2));
    return QVariantMap{{"ok", true}, {"iterations", iterations}, {"final", finalRows}, {"trace", traceRows}, {"standing", standingRows},
        {"cutScore", cutScore}, {"summary", summary}};
}

QVariantMap desiresImpl(const QVariantList& slotList, const QString& potNameIn, int maxTimes, bool secondEnabled, int simulations,
    const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    const Deck deck = sidera::probability::readSlots(slotList);
    const QString pot = potNameIn.trimmed().isEmpty() ? QStringLiteral("强欲而金满之壶") : potNameIn.trimmed();
    if (maxTimes < 1 || maxTimes > 3) throw ProbError(QStringLiteral("发动次数上限需为 1-3"));
    if (simulations < 100) simulations = 100;
    if (simulations > 5000000) throw ProbError(QStringLiteral("模拟局数过大"));
    if (deck.total < 17) throw ProbError(QStringLiteral("卡组不足 17 张（起手5 + 除外10 + 抽2），无法模拟"));
    if (!deck.names.contains(pot)) throw ProbError(QStringLiteral("卡组中没有「%1」（可修改强贪壶卡名）").arg(pot));
    std::vector<int> base; base.reserve(size_t(deck.total));
    for (int i = 0; i < deck.names.size(); ++i) for (int k = 0; k < deck.counts[size_t(i)]; ++k) base.push_back(i);
    const int potIdx = int(deck.names.indexOf(pot));
    struct Agg { long long n = 0, f1 = 0, d1 = 0, f2 = 0, d2 = 0, of = 0, od = 0; };
    std::vector<Agg> agg(size_t(deck.names.size()));
    for (int i = 0; i < deck.names.size(); ++i) agg[size_t(i)].n = deck.counts[size_t(i)];
    long long firstPot = 0, firedGE1 = 0, avail2 = 0, drawnPot2 = 0, firedGE2 = 0;
    std::mt19937_64 rng(0xD3515E5ULL);
    for (int it = 0; it < simulations; ++it) {
        if ((it & 0x3FF) == 0) { if (cancelled.load()) throw ProbError(QStringLiteral("已取消")); if (progress) progress(int(100LL * it / simulations)); }
        std::shuffle(base.begin(), base.end(), rng);
        std::vector<int> hand(base.begin(), base.begin() + std::min(5, int(base.size())));
        std::vector<int> pool(base.begin() + std::min(5, int(base.size())), base.end());
        const bool hadPot = std::find(hand.begin(), hand.end(), potIdx) != hand.end();
        if (hadPot) ++firstPot;
        int fired = 0; bool avail2Flag = false, drawnPot2Flag = false;
        std::vector<int> f1, d1, f2, d2, othersF, othersD;
        for (int k = 1; k <= maxTimes; ++k) {
            if (!secondEnabled && k >= 2) break;
            auto hit = std::find(hand.begin(), hand.end(), potIdx);
            if (hit == hand.end()) break;
            hand.erase(hit);
            std::vector<int> ban(pool.begin(), pool.begin() + std::min(10, int(pool.size())));
            pool.erase(pool.begin(), pool.begin() + std::min(10, int(pool.size())));
            std::vector<int> dr(pool.begin(), pool.begin() + std::min(2, int(pool.size())));
            pool.erase(pool.begin(), pool.begin() + std::min(2, int(pool.size())));
            hand.insert(hand.end(), dr.begin(), dr.end());
            ++fired;
            if (k == 1) {
                f1 = ban; d1 = dr;
                if (std::find(hand.begin(), hand.end(), potIdx) != hand.end()) avail2Flag = true;
                if (std::find(dr.begin(), dr.end(), potIdx) != dr.end()) drawnPot2Flag = true;
            } else if (k == 2) { f2 = ban; d2 = dr; }
            else { othersF.insert(othersF.end(), ban.begin(), ban.end()); othersD.insert(othersD.end(), dr.begin(), dr.end()); }
        }
        if (fired >= 1) {
            ++firedGE1;
            for (int c : f1) ++agg[size_t(c)].f1; for (int c : d1) ++agg[size_t(c)].d1;
            if (avail2Flag) ++avail2; if (drawnPot2Flag) ++drawnPot2;
            for (int c : othersF) ++agg[size_t(c)].of; for (int c : othersD) ++agg[size_t(c)].od;
        }
        if (fired >= 2) {
            ++firedGE2;
            for (int c : f2) ++agg[size_t(c)].f2; for (int c : d2) ++agg[size_t(c)].d2;
        }
    }
    if (progress) progress(100);
    QVariantList rows;
    std::vector<int> order(size_t(deck.names.size())); for (int i = 0; i < deck.names.size(); ++i) order[size_t(i)] = i;
    std::stable_sort(order.begin(), order.end(), [&](int a, int b) { return agg[size_t(a)].n > agg[size_t(b)].n; });
    bool anyOthers = false;
    for (const auto& a : agg) if (a.of + a.od > 0) anyOthers = true;
    for (int i : order) {
        const Agg& a = agg[size_t(i)];
        rows.append(QVariantMap{{"name", deck.names[i]}, {"count", a.n}, {"f1", a.f1}, {"d1", a.d1}, {"f2", a.f2}, {"d2", a.d2}, {"otherF", a.of}, {"otherD", a.od}, {"isPot", i == potIdx}});
    }
    return QVariantMap{{"ok", true}, {"simulations", simulations}, {"pot", pot}, {"maxTimes", maxTimes}, {"secondEnabled", secondEnabled}, {"showOthers", maxTimes >= 3 && anyOthers},
        {"firstPot", firstPot}, {"firedGE1", firedGE1}, {"avail2", avail2}, {"drawnPot2", drawnPot2}, {"firedGE2", firedGE2}, {"rows", rows}};
}
} // anonymous namespace

QVariantMap cutline(int players, int rounds, int cuts, double drawPercent, bool drawScores, int highPlayers, int lowPlayers, bool lastRoundDraw, bool precise,
    const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    return cutlineImpl(players, rounds, cuts, drawPercent, drawScores, highPlayers, lowPlayers, lastRoundDraw, precise, cancelled, progress);
}

QVariantMap desires(const QVariantList& slotList, const QString& potName, int maxTimes, bool secondEnabled, int simulations,
    const std::atomic<bool>& cancelled, const ProgressFn& progress) {
    return desiresImpl(slotList, potName, maxTimes, secondEnabled, simulations, cancelled, progress);
}

// ---------- 计算记录对比 ----------
namespace {
QString cardListText(const QVariantMap& record) {
    QStringList parts;
    for (const QVariant& v : record.value(QStringLiteral("cards")).toList()) {
        const QVariantMap c = v.toMap();
        const int count = c.value(QStringLiteral("count")).toInt();
        if (count > 0) parts << QStringLiteral("%1×%2").arg(c.value(QStringLiteral("name")).toString()).arg(count);
    }
    return parts.join(QStringLiteral("、"));
}
}
QString binomial(int n, int k) {
    if (n < 0 || k < 0 || k > n) return QStringLiteral("0");
    CombCache cache;
    return QString::fromStdString(cache.get(n, k).toString());
}

QVariantMap compareRecords(const QVariantMap& a, const QVariantMap& b) {
    const double pA = a.value(QStringLiteral("probability")).toDouble();
    const double pB = b.value(QStringLiteral("probability")).toDouble();
    QMap<QString,int> mapA, mapB;
    for (const QVariant& v : a.value(QStringLiteral("cards")).toList()) {
        const QVariantMap c = v.toMap(); const int count = c.value(QStringLiteral("count")).toInt();
        if (count > 0) mapA[c.value(QStringLiteral("name")).toString()] = count;
    }
    for (const QVariant& v : b.value(QStringLiteral("cards")).toList()) {
        const QVariantMap c = v.toMap(); const int count = c.value(QStringLiteral("count")).toInt();
        if (count > 0) mapB[c.value(QStringLiteral("name")).toString()] = count;
    }
    QVariantList cards;
    QSet<QString> names; for (auto it = mapA.cbegin(); it != mapA.cend(); ++it) names.insert(it.key()); for (auto it = mapB.cbegin(); it != mapB.cend(); ++it) names.insert(it.key());
    for (const QString& nm : names) {
        const int ca = mapA.value(nm, 0), cb = mapB.value(nm, 0);
        cards.append(QVariantMap{{"name", nm}, {"a", ca}, {"b", cb}, {"delta", cb - ca}});
    }
    return QVariantMap{{"ok", true}, {"probabilityA", pA}, {"probabilityB", pB}, {"probabilityDelta", pB - pA},
        {"dateA", a.value(QStringLiteral("date")).toString()}, {"dateB", b.value(QStringLiteral("date")).toString()},
        {"methodA", a.value(QStringLiteral("method")).toString()}, {"methodB", b.value(QStringLiteral("method")).toString()},
        {"totalA", a.value(QStringLiteral("total")).toString()}, {"totalB", b.value(QStringLiteral("total")).toString()},
        {"drawsA", a.value(QStringLiteral("draws")).toString()}, {"drawsB", b.value(QStringLiteral("draws")).toString()},
        {"conditionA", a.value(QStringLiteral("condition")).toString()}, {"conditionB", b.value(QStringLiteral("condition")).toString()},
        {"cards", cards}};
}

QString recordsCsv(const QVariantList& records) {
    auto csvEscape = [](QString str) {
        str.replace('"', "\"\"");
        if (str.contains(',') || str.contains('\n') || str.contains('\r')) return "\"" + str + "\"";
        return str;
    };
    auto label = [](int index) { return index < 26 ? QString(QChar('A' + index)) : QStringLiteral("A") + QChar('A' + index - 26); };
    QStringList headers{QStringLiteral("日期"), QStringLiteral("概率"), QStringLiteral("卡组总数"), QStringLiteral("抽卡数"), QStringLiteral("满足条件的组合数"), QStringLiteral("总组合数"), QStringLiteral("逻辑判断条件"), QStringLiteral("计算方式")};
    for (int i = 0; i < 50; ++i) { headers << (label(i) + "卡名") << (label(i) + "数量"); }
    QString out = QStringLiteral("\uFEFF") + headers.join(',') + QLatin1Char('\n');
    for (const QVariant& value : records) {
        const QVariantMap r = value.toMap();
        QStringList cols{csvEscape(r.value(QStringLiteral("date")).toString()), csvEscape(r.value(QStringLiteral("probabilityText")).toString()),
            csvEscape(r.value(QStringLiteral("total")).toString()), csvEscape(r.value(QStringLiteral("draws")).toString()),
            csvEscape(r.value(QStringLiteral("valid")).toString()), csvEscape(r.value(QStringLiteral("totalCombinations")).toString()),
            csvEscape(r.value(QStringLiteral("condition")).toString()), csvEscape(r.value(QStringLiteral("method")).toString())};
        const QVariantList cards = r.value(QStringLiteral("cards")).toList();
        for (int i = 0; i < 50; ++i) {
            const QVariantMap c = i < cards.size() ? cards.at(i).toMap() : QVariantMap{};
            cols << csvEscape(c.value(QStringLiteral("name")).toString()) << csvEscape(c.value(QStringLiteral("count")).toString());
        }
        out += cols.join(',') + QLatin1Char('\n');
    }
    return out;
}

}
