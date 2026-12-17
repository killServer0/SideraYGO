#include "continuous_shadow.h"

namespace sidera::engine {
// 每局独立进程，按收到的顺序推进。中途失配时从最新公开场面恢复。
void shadowDuel() {
    set_card_reader(ygo::DataManager::CardReader);
    set_script_reader(ygo::DataManager::ScriptReaderEx);
    set_message_handler(onMessage);
    Continuous probe;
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
