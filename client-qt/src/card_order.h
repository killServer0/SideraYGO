#pragma once

#include <QtGlobal>

namespace sidera {

// 牌表排序与卡库检索共用原版 DataManager::deck_sort_lv 的顺序。
struct CardOrderKey {
    quint32 code;
    quint64 type;
    int level, attack, defense;

    bool operator<(const CardOrderKey& other) const {
        if((type & 7) != (other.type & 7)) return (type & 7) < (other.type & 7);
        if((type & 7) == 1) {
            const auto frame = [](quint64 t) { return (t & 0x48020c0) ? (t & 0x48020c1) : (t & 0x31); };
            if(frame(type) != frame(other.type)) return frame(type) < frame(other.type);
            if(level != other.level) return level > other.level;
            if(attack != other.attack) return attack > other.attack;
            if(defense != other.defense) return defense > other.defense;
        } else if((type & 0xfffffff8) != (other.type & 0xfffffff8)) {
            return (type & 0xfffffff8) < (other.type & 0xfffffff8);
        }
        return code < other.code;
    }
};

}
