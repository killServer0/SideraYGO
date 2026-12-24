#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <string>
#include <vector>

namespace sidera::probability {

// 无符号大整数：组合枚举所需的乘小整数、乘大整数、加法与十进制表示。使用 2^32 进制小端肢。
class BigUInt {
public:
    BigUInt() = default;
    BigUInt(uint64_t value) {
        while (value) { limbs_.push_back(uint32_t(value)); value >>= 32; }
    }
    bool isZero() const { return limbs_.empty(); }
    BigUInt& operator+=(const BigUInt& other) { add(other); return *this; }
    void trim() { while (!limbs_.empty() && limbs_.back() == 0) limbs_.pop_back(); }
    void add(const BigUInt& other) {
        const size_t n = std::max(limbs_.size(), other.limbs_.size());
        limbs_.resize(n, 0);
        uint64_t carry = 0;
        for (size_t i = 0; i < n; ++i) {
            const uint64_t sum = uint64_t(limbs_[i]) + (i < other.limbs_.size() ? other.limbs_[i] : 0) + carry;
            limbs_[i] = uint32_t(sum);
            carry = sum >> 32;
        }
        if (carry) limbs_.push_back(uint32_t(carry));
    }
    // factor 不超过 uint32_t 最大值时 32x32+进位不会溢出 64 位；供小因子（卡组张数、1e9）使用。
    void multiplySmall(uint64_t factor) {
        if (factor == 0 || limbs_.empty()) { limbs_.clear(); return; }
        uint64_t carry = 0;
        for (size_t i = 0; i < limbs_.size(); ++i) {
            const uint64_t cur = uint64_t(limbs_[i]) * factor + carry;
            limbs_[i] = uint32_t(cur);
            carry = cur >> 32;
        }
        while (carry) { limbs_.push_back(uint32_t(carry)); carry >>= 32; }
        trim();
    }
    static BigUInt multiply(const BigUInt& a, const BigUInt& b) {
        if (a.isZero() || b.isZero()) return {};
        BigUInt result;
        result.limbs_.assign(a.limbs_.size() + b.limbs_.size(), 0);
        for (size_t i = 0; i < a.limbs_.size(); ++i) {
            uint64_t carry = 0;
            for (size_t j = 0; j < b.limbs_.size(); ++j) {
                // 32x32 位乘积拆成高低两半，避免 a*b + res + carry 溢出 64 位。
                const uint64_t prod = uint64_t(a.limbs_[i]) * b.limbs_[j];
                const uint64_t lo = uint32_t(prod), hi = prod >> 32;
                const uint64_t sum = uint64_t(result.limbs_[i + j]) + lo + carry;
                result.limbs_[i + j] = uint32_t(sum);
                carry = hi + (sum >> 32);
            }
            size_t k = i + b.limbs_.size();
            while (carry) {
                const uint64_t sum = uint64_t(result.limbs_[k]) + (carry & 0xffffffffULL);
                result.limbs_[k] = uint32_t(sum);
                carry = (carry >> 32) + (sum >> 32);
                ++k;
            }
        }
        result.trim();
        return result;
    }
    std::string toString() const {
        if (isZero()) return "0";
        std::vector<uint32_t> work = limbs_;
        std::vector<uint32_t> chunks;
        while (!work.empty()) {
            uint64_t rem = 0;
            for (size_t i = work.size(); i-- > 0;) {
                const uint64_t cur = (rem << 32) | work[i];
                work[i] = uint32_t(cur / 1000000000ULL);
                rem = cur % 1000000000ULL;
            }
            while (!work.empty() && work.back() == 0) work.pop_back();
            chunks.push_back(uint32_t(rem));
        }
        std::string out;
        for (size_t i = chunks.size(); i-- > 0;) {
            char buf[10]; int len = 0;
            uint32_t v = chunks[i];
            do { buf[len++] = char('0' + v % 10); v /= 10; } while (v);
            if (i != chunks.size() - 1) while (len < 9) buf[len++] = '0';
            for (int j = len - 1; j >= 0; --j) out.push_back(buf[j]);
        }
        return out;
    }
    long double toLongDouble() const {
        long double result = 0;
        for (size_t i = limbs_.size(); i-- > 0;) result = result * 4294967296.0L + limbs_[i];
        return result;
    }
    double toDouble() const { return double(toLongDouble()); }
private:
    std::vector<uint32_t> limbs_;
};

}
