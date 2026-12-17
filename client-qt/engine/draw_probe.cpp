#include "shadow_board.h"

namespace sidera::engine {
// 已同步的场面可直接用于下一次试算。试算修改了核心，下一帧必须以服务器状态重新建场。
void shadowDuel() {
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    SnapshotProbe probe;
    std::string line;
    while(std::getline(std::cin,line)) {
        if(line.size()>1048576)throw wire::Error("场面快照过长");
        const auto input=QJsonDocument::fromJson(QByteArray::fromStdString(line)).object();
        const auto reply=probe.request(input);
        std::cout<<QJsonDocument(reply).toJson(QJsonDocument::Compact).constData()<<std::endl;
        if(!contentError().isEmpty())break;
    }
}
}
