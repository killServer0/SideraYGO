#include "practice_probe.h"
#include "duel_protocol.h"
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

namespace sidera {
namespace {
QByteArray readBounded(const QString& path,qint64 limit) {
    QFile f(path);
    if(!f.open(QIODevice::ReadOnly) || f.size()>limit)return {};
    return f.readAll();
}

// 试算必须重现同一个候选列表，且下一道问题正是同调合计。不能跨过其他决策。
QByteArray lastSelection(const QByteArray& cache,const QByteArray& expected={}) {
    try {
        wire::Reader input(cache);
        const auto magic=input.take(6);
        // 正常推进收到增量，撤销和试选收到从开局开始的完整记录。
        if(magic!="YQPR1\n" && !(expected.isEmpty() && magic=="YQPD1\n"))return {};
        QByteArray previous,last;
        quint32 hint=0;
        while(input.left()) {
            const auto message=input.take(int(input.u32()));
            if(message.isEmpty())return {};
            const int kind=quint8(message[0]);
            if(kind==2 && message.size()==7 && message[1]==3)hint=wire::Reader(message.mid(3)).u32();
            if((kind>=10 && kind<=26) || kind==132 || (kind>=140 && kind<=143)) {
                previous=last;last=message;
                if(input.left())hint=0;
            }
            if(!input.left() && (message!=last || hint!=512))return {};
        }
        if(!expected.isEmpty())
            return previous==expected && last.startsWith(QByteArray::fromHex("170000")) ? last : QByteArray{};
        if(last.size()<6 || !last.startsWith(QByteArray::fromHex("0f00010101")))return {};
        const int n=quint8(last[5]);
        if(!n || n>7 || last.size()!=6+8*n)return {};
        for(int i=0;i<n;++i)if(last[10+8*i]!=0 || last[11+8*i]!=4)return {};
        return last;
    } catch(const wire::Error&) {return {};}
}
}

PracticeProbe::PracticeProbe(const QString& engine,const QString& root,QObject* parent,const QString& superPre):QObject(parent) {
    process_.setProgram(engine);
    process_.setWorkingDirectory(dir_.path());
    process_.setArguments({"--data",root,"--super-pre",superPre,"--practice",dir_.filePath("trial.json"),"--output",dir_.filePath("trial.bin")});
#ifdef Q_OS_WIN
    process_.setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments* args){args->flags|=CREATE_NO_WINDOW;});
#endif
    timer_.setSingleShot(true);
    connect(&timer_,&QTimer::timeout,this,&PracticeProbe::finish);
    connect(&process_,&QProcess::errorOccurred,this,[this](QProcess::ProcessError err){
        if(err==QProcess::FailedToStart)finish();
    });
    connect(&process_,&QProcess::finished,this,[this](int code,QProcess::ExitStatus status) {
        if(!done_)return;
        if(code!=0 || status!=QProcess::NormalExit){finish();return;}
        const auto sum=lastSelection(readBounded(dir_.filePath("trial.bin"),64*1024*1024),question_);
        sums_.append(sum);
        if(sum.isEmpty() || sums_.size()==quint8(question_[5]))finish();
        else next();
    });
}
PracticeProbe::~PracticeProbe() {
    process_.disconnect(this);
    if(process_.state()!=QProcess::NotRunning){process_.kill();process_.waitForFinished(1000);}
}
QByteArray PracticeProbe::question(const QByteArray& cache) {
    if(!cache.contains(QByteArray::fromHex("02030000020000")))return {};
    return lastSelection(cache);
}
bool PracticeProbe::start(const QByteArray& question,const QString& input,Result done) {
    question_=question;
    if(question_.isEmpty() || !dir_.isValid())return false;
    input_=QJsonDocument::fromJson(readBounded(input,1024*1024)).object();
    if(input_.isEmpty())return false;
    done_=std::move(done);
    // 所有候选共用一次预算，超时不阻塞正式练习进程。
    timer_.start(1200);
    next();
    return true;
}
void PracticeProbe::next() {
    auto data=input_;
    auto history=data["responses"].toArray();
    QByteArray choice(1,char(1));choice.append(char(sums_.size()));
    history.append(QString::fromLatin1(choice.toBase64()));
    data["responses"]=history;
    data["reset"]=true;
    QFile file(dir_.filePath("trial.json"));
    const auto bytes=QJsonDocument(data).toJson(QJsonDocument::Compact);
    if(!file.open(QIODevice::WriteOnly) || file.write(bytes)!=bytes.size()){finish();return;}
    file.close();
    process_.start();
}
void PracticeProbe::finish() {
    if(!done_)return;
    timer_.stop();
    auto done=std::move(done_);
    done_=nullptr;
    if(process_.state()!=QProcess::NotRunning)process_.kill();
    // 不拼接部分试算。空元素表示引擎明确走了不同的选择分支。
    if(!sums_.contains(QByteArray{}) && sums_.size()!=quint8(question_[5]))sums_.clear();
    done(sums_);
}
}
