#pragma once
#include "deck_document.h"
#include <QAbstractListModel>
#include <QFutureWatcher>
#include <QVariantMap>
#include <QUrl>
#include <functional>

namespace sidera {
class CardCatalog;
QVariantList listReplayFiles(const QString& path);

class ReplayIndex : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY progressChanged)
    Q_PROPERTY(int scanned READ scanned NOTIFY progressChanged)
public:
    explicit ReplayIndex(QObject* parent):QAbstractListModel(parent) {}
    ~ReplayIndex() override;
    void scan(const QString& directory,const CardCatalog& catalog);
    Q_INVOKABLE QString renameReplay(const QUrl& file,const QString& name);
    Q_INVOKABLE QString deleteReplay(const QUrl& file);
    void setRecycler(std::function<bool(const QString&)> recycler) {recycler_=std::move(recycler);}
    Q_INVOKABLE void clear();
    Q_INVOKABLE void filter(const QString& text);
    Q_INVOKABLE QVariantMap get(int row) const;
    DeckList deck(int row,int seat) const;
    bool busy() const {return watcher_!=nullptr;}
    int scanned() const {return int(entries_.size());}
    int rowCount(const QModelIndex& parent={}) const override {return parent.isValid()?0:int(visible_.size());}
    QVariant data(const QModelIndex& index,int role) const override;
    QHash<int,QByteArray> roleNames() const override {return {{Qt::UserRole,"record"}};}
signals:
    void progressChanged();
private:
    struct Entry {QVariantMap record;QString keywords;DeckList decks[2];};
    using Batch=QList<Entry>;
    void append(const Batch& batch);
    bool matches(const Entry& entry) const;
    std::function<bool(const QString&)> recycler_;
    enum class Action { Rename, Delete };
    QString changeFile(const QUrl& file,Action action,QString name);
    QString directory_;
    Batch entries_;
    QList<int> visible_;
    QStringList terms_;
    QFutureWatcher<Batch>* watcher_=nullptr;
};
}
