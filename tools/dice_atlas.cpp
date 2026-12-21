// 生成 DiceRoll.qml 的六面白瓷骰子图集。只在调整造型时运行，无需随游戏构建。
// g++ -O3 -std=c++17 tools/dice_atlas.cpp -o build/dice_atlas
// 在临时目录运行 dice_atlas，对每张图执行 ffmpeg -i <name>.pam -lossless 1 <name>.webp
// 将生成的 WebP 放入 client-qt/qml/art/dice/。
#include <algorithm>
#include <cmath>
#include <fstream>
#include <string>
#include <vector>

using namespace std;

struct V {
    double x, y, z;
    V operator+(V a) const { return {x + a.x, y + a.y, z + a.z}; }
    V operator-(V a) const { return {x - a.x, y - a.y, z - a.z}; }
    V operator*(double f) const { return {x * f, y * f, z * f}; }
    double dot(V a) const { return x * a.x + y * a.y + z * a.z; }
    double len() const { return sqrt(dot(*this)); }
    V unit() const { return *this * (1. / max(1e-9, len())); }
};
double sq(double x) {
    return x * x;
}
double sat(double a) {
    return clamp(a, 0., 1.);
}
double smooth(double a) {
    double t = sat(a);
    return t * t * (3 - 2 * t);
}
V mix(V a, V b, double t) {
    return a + (b - a) * sat(t);
}
constexpr V white{255, 255, 255};

struct Die {
    V right, down, front, wi, wj, view;
    int top, side, bottom;
    bool pink;
    Die(int value, bool opponent, double spin) : top(value), pink(opponent) {
        int sides[] = {0, 3, 3, 6, 1, 3, 4}, bases[] = {0, 5, 1, 5, 5, 6, 5};
        side = sides[value];
        bottom = bases[value];
        // 不同点数的翻滚方向和圈数略有区别。最后一帧始终正对指定点数。
        const double ax = .19 + spin * (7.7 + (value % 3) * .63), ay = -.219 + spin * (value % 2 ? -4.4 : 5.1);
        const double cx = cos(ax), sx = sin(ax), cy = cos(ay), sy = sin(ay);
        right = {cy, 0, -sy};
        down = {sx * sy, cx, sx * cy};
        front = {cx * sy, -sx, cx * cy};
        wi = {right.x, down.x, front.x};
        wj = {right.y, down.y, front.y};
        view = {right.z, down.z, front.z};
    }
    V world(V a) const { return {wi.dot(a), wj.dot(a), view.dot(a)}; }
    // 光线与一体圆角方块求交，棱和角共用连续的表面法线。
    bool trace(double x, double y, V &col) const {
        constexpr double R = .325, f = 1. - R;
        const auto outside = [](double x) { return x - clamp(x, -f, +f); };
        V start = wi * x + wj * y, p, n;
        double z = 1.64;
        int it = 0;
        for (; it < 88; it++) {
            p = start + view * z;
            n = {outside(p.x), outside(p.y), outside(p.z)};
            const double dist = n.len() - R;
            if (dist < .00002)
                break;
            if (n.dot(view) <= 0 || z < -1.7)
                return false;
            z -= dist;
        }
        if (it >= 88)
            return false;
        n = n.unit();
        V N = world(n);
        const double nx = abs(n.x), ny = abs(n.y), nz = abs(n.z);
        const double largest = max({nx, ny, nz});
        const double key = N.dot({-.32, -.51, .798});
        const double illumination = .33 + .34 * max(0., key) + .33 * max(0., N.z) - .16 * N.y + .055 * N.x;
        V body = mix({144, 162, 192}, {255, 254, 249}, illumination);
        body =
            body + white * ((-.022 * y - .02 * x) + .036 * exp(-sq((N.x + .28) / .31) - sq((N.y + .16) / .16)));
        const V hue = pink ? V{255, 64, 113} : V{27, 194, 253};
        const V light = pink ? V{255, 192, 208} : V{163, 244, 255};
        // 三面会合处留出白瓷，高光沿圆弧最亮处逐渐淡出。
        double angle = acos(min(1., largest));

        const double facing = nz >= max(nx, ny) ? abs(front.z) : nx >= ny ? abs(right.z) : abs(down.z);
        const double strength = .84 + .16 * smooth((facing - .19) * 1.30);
        double edge = exp(-sq((angle - .568) / .075));
        double sheen = exp(-sq((angle - .567) / .175));
        body = mix(body, hue, strength * (.34 * sheen + .68 * edge));
        body = mix(body, light, .15 * strength * exp(-sq((angle - .54) / .032)));
        body = mix(body, white, .55 * exp(-sq((key - .955) / .048)) * smooth(angle / .17));
        body = mix(body, white, .19 * exp(-sq((N.x - .5) / .21) - sq((N.y - .63) / .42)));
        double u, v, sign;
        int val;
        V U, W;
        if (nz >= max(nx, ny)) {
            val = top;
            u = p.x;
            v = p.y;
            sign = n.z;
            U = right;
            W = down;
        } else if (nx >= ny) {
            val = side;
            u = p.z;
            v = p.y;
            sign = n.x;
            U = front;
            W = down;
        } else {
            val = bottom;
            u = p.x;
            v = p.z;
            sign = n.y;
            U = right;
            W = front;
        }
        if (sign < 0)
            val = 7 - val;
        // 凹点完整落在平面内，侧面的余量与正面一致。
        if (abs(u) < f && abs(v) < f) {
            const double s = .441, rad = val == 1 ? .262 : .169;
            double nearest = 5, du = 0, dv = 0;
            auto pip = [&](double a, double b) {
                const double l = sq(u - a) + sq(v - b);
                if (l < nearest) {
                    nearest = l;
                    du = u - a;
                    dv = v - b;
                }
            };
            if (val % 2)
                pip(0, 0);
            if (val >= 2) {
                pip(-s, -s);
                pip(s, s);
            }
            if (val >= 4) {
                pip(-s, s);
                pip(s, -s);
            }
            if (val == 6) {
                pip(-s, 0);
                pip(s, 0);
            }
            double r = sqrt(nearest) / rad;
            if (r < 1.15) {
                V off = U * (du / rad) + W * (dv / rad);
                double lip = exp(-sq((r - 1.) / .09));
                body = mix(body, mix(V{71, 81, 100}, white, smooth(.56 + .6 * off.y)),
                           lip * (.37 + .57 * abs(off.y)));
                if (r < 1.) {
                    const double shine = exp(-sq((off.y - .53) / .54) - sq((off.x - .05) / .82));
                    V pool = mix(pink ? V{140, 10, 37} : V{9, 33, 82}, pink ? V{240, 38, 69} : V{28, 82, 160},
                                 .82 - .59 * r * r + .32 * off.y);
                    pool = mix(pool, pink ? V{255, 113, 123} : V{87, 157, 245}, .8 * shine);
                    pool = mix(pool, V{20, 20, 35}, .26 * sq(1. - N.z));
                    body = mix(body, pool, smooth((1. - r) / .06));
                }
            }
        }
        col = body;
        return true;
    }
};

int main() {
    // 6 列 5 行，在约半秒的投掷中按 60 帧采样。画幅为边长的 1.6 倍，留出抗锯齿边距。
    constexpr int columns = 6, rows = 5, tile = 192, width = columns * tile, height = rows * tile;
    constexpr int samples = 2;
    for (int player = 0; player < 2; ++player)
        for (int value = 1; value <= 6; ++value) {
            vector<unsigned char> pixels(width * height * 4);
            for (int frame = 0; frame < columns * rows; ++frame) {
                const double t = double(frame) / (columns * rows - 1);
                const Die die(value, player == 1, (1. - t) * (1. - .62 * t));
                for (int y = 0; y < tile; y++)
                    for (int x = 0; x < tile; x++) {
                        V sum{};
                        int hits = 0;
                        for (int b = 0; b < samples; b++)
                            for (int a = 0; a < samples; a++) {
                                V color;
                                if (die.trace((x + (a + .5) / samples) * 3.2 / tile - 1.6,
                                              (y + (b + .5) / samples) * 3.2 / tile - 1.6, color)) {
                                    sum = sum + color;
                                    hits++;
                                }
                            }
                        if (!hits)
                            continue;
                        auto out =
                            &pixels[((frame / columns * tile + y) * width + frame % columns * tile + x) * 4];
                        auto byte = [hits](double c) {
                            return static_cast<unsigned char>(clamp(int(c / hits + .5), 0, 255));
                        };
                        out[0] = byte(sum.x);
                        out[1] = byte(sum.y);
                        out[2] = byte(sum.z);
                        out[3] = 255 * hits / (samples * samples);
                    }
            }
            ofstream file(string(player ? "red-" : "blue-") + to_string(value) + ".pam", ios::binary);
            file << "P7\nWIDTH " << width << "\nHEIGHT " << height
                 << "\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n";
            file.write(reinterpret_cast<const char *>(pixels.data()), pixels.size());
            if (!file)
                return 1;
        }
}
