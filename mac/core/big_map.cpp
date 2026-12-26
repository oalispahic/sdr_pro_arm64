#include "big_map.h"

#include <CoreText/CoreText.h>
#include <dirent.h>
#include <fcntl.h>
#include <strings.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <vector>

#include "gfx.h"

// The original's readers of the map files, in a namespace of their own and opened up: how the files are
// laid out and what each kind of road looks like then stays in one place. What they include comes above.
#define private public
namespace tiles {
#include "../../src/geo.cpp"
#include "../../src/streets.cpp"
}  // namespace tiles
#undef private

using namespace tiles;

struct BigMap::Files {
    MapData map;
    Streets streets;
};

BigMap::BigMap(const std::string& folder) : files_(std::make_unique<Files>()) {
    files_->map.open(folder + "/map.bin");
    if (DIR* d = opendir(folder.c_str())) {
        while (const dirent* e = readdir(d))
            if (std::strncmp(e->d_name, "streets_", 8) == 0) files_->streets.open(folder + "/" + e->d_name);
        closedir(d);
    }
}
BigMap::~BigMap() = default;
bool BigMap::ready() const { return files_->map.ready(); }

namespace {
constexpr Rgb kSea = 0x080C18, kGround = 0x121A31;

struct Spread {  // a box on the screen
    double x0, y0, x1, y1;
    bool meets(const Spread& o) const { return x0 < o.x1 && o.x0 < x1 && y0 < o.y1 && o.y0 < y1; }
};

class Painter {
public:
    Painter(const BigView& b, const MapData& map, const Streets& streets, const std::function<bool()>& stop) : b_(b), map_(map), streets_(streets), stop_(stop) {
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        g_ = CGBitmapContextCreate(nullptr, static_cast<size_t>(b.w * b.scale), static_cast<size_t>(b.h * b.scale), 8, 0, space, static_cast<uint32_t>(kCGImageAlphaNoneSkipFirst) | static_cast<uint32_t>(kCGBitmapByteOrder32Little));
        CGColorSpaceRelease(space);
        if (!g_) return;
        CGContextTranslateCTM(g_, 0, b.h * b.scale);
        CGContextScaleCTM(g_, b.scale, -b.scale);
        CGContextSetLineCap(g_, kCGLineCapRound);
        CGContextSetLineJoin(g_, kCGLineJoinRound);
        CGContextSetShouldSmoothFonts(g_, false);
        v_.middle = {b.lat, b.lon};
        v_.km = b.per * 320;  // what the original's sizes and limits are measured in
        v_.cx = static_cast<int>(b.w / 2), v_.cy = static_cast<int>(b.h / 2);
        nw_ = v_.at(-20, -20), se_ = v_.at(static_cast<float>(b.w) + 20, static_cast<float>(b.h) + 20);
    }
    ~Painter() {
        if (g_) CGContextRelease(g_);
        for (auto& [_, f] : fonts_) CFRelease(f);
    }

    CGImageRef draw() {
        if (!g_) return nullptr;
        fill(kSea);
        CGContextFillRect(g_, CGRectMake(0, 0, b_.w, b_.h));
        if (!map_.ready()) return CGBitmapContextCreateImage(g_);
        area(MapData::kLand, kGround, 0x2C3860);
        area(MapData::kLakes, kSea, 0x1F4468);
        for (const Streets::File& f : streets_.files_)
            if (v_.km <= Streets::kWidest && touches(f)) detailed_.push_back(&f);
        if (stop_()) return nullptr;
        // The plain map's rivers and roads, except where there are streets.
        CGContextSaveGState(g_);
        if (!detailed_.empty()) leave_out_streets();
        if (v_.km < 1500) paths(MapData::kRivers, 0x1F4468, 1);
        if (v_.km < 1200) paths(MapData::kRoads, 0x2A3555, 1.2);
        CGContextRestoreGState(g_);
        for (const Streets::File* f : detailed_) {
            streets(*f);
            if (stop_()) return nullptr;
        }
        paths(MapData::kBorders, 0x4A5788, 1.4);
        if (v_.km >= 5) towns();
        for (const Streets::File* f : detailed_) street_names(*f);
        if (v_.km < 5) towns();
        return stop_() ? nullptr : CGBitmapContextCreateImage(g_);
    }

private:
    void fill(Rgb c) { CGContextSetRGBFillColor(g_, (c >> 16 & 255) / 255., (c >> 8 & 255) / 255., (c & 255) / 255., 1); }
    void stroke(Rgb c, double wide) {
        CGContextSetRGBStrokeColor(g_, (c >> 16 & 255) / 255., (c >> 8 & 255) / 255., (c & 255) / 255., 1);
        CGContextSetLineWidth(g_, wide);
    }

    // ---- the plain map

    // One line or ring of the file into the path, without steps too small to see.
    void trace(CGMutablePathRef p, const MapData::Row& r) {
        Reader in{map_.rows<uint8_t>(MapData::kBlob) + r.at};
        double lx = 0, ly = 0;
        for (uint32_t k = 0; k < r.points; ++k) {
            in.step();
            const Place at{in.y / 1e3, in.x / 1e3};
            const double x = v_.x(at), y = v_.y(at);
            if (k && k + 1 < r.points && std::fabs(x - lx) < 0.5 && std::fabs(y - ly) < 0.5) continue;
            if (k) CGPathAddLineToPoint(p, nullptr, x, y);
            else CGPathMoveToPoint(p, nullptr, x, y);
            lx = x, ly = y;
        }
    }
    bool away(const MapData::Row& r) const { return r.lat0 / 1e3 > nw_.lat || r.lat1 / 1e3 < se_.lat || r.lon0 / 1e3 > se_.lon || r.lon1 / 1e3 < nw_.lon; }
    void area(int which, Rgb ink, Rgb edge) {
        const auto* r = map_.rows<MapData::Row>(which);
        CGMutablePathRef p = CGPathCreateMutable();
        for (uint32_t i = 0; i < map_.part(which).count; ++i) {
            if (away(r[i]) || (r[i].lat1 - r[i].lat0) / 1e3 * 111 / b_.per < 1.5) continue;
            trace(p, r[i]);
            CGPathCloseSubpath(p);
        }
        fill(ink);
        CGContextAddPath(g_, p), CGContextEOFillPath(g_);
        stroke(edge, 1);
        CGContextAddPath(g_, p), CGContextStrokePath(g_);
        CGPathRelease(p);
    }
    void paths(int which, Rgb ink, double wide) {
        const auto* r = map_.rows<MapData::Row>(which);
        stroke(ink, wide);
        for (uint32_t i = 0; i < map_.part(which).count; ++i) {
            if (away(r[i])) continue;
            CGMutablePathRef p = CGPathCreateMutable();
            trace(p, r[i]);
            CGContextAddPath(g_, p), CGContextStrokePath(g_);
            CGPathRelease(p);
        }
    }

    // ---- streets, where there are any

    bool touches(const Streets::File& f) const {
        const auto& g = f.grid(true);
        return nw_.lon * 1e5 < g.lon + static_cast<double>(g.w) * g.wide && se_.lon * 1e5 > g.lon && se_.lat * 1e5 < g.lat + static_cast<double>(g.h) * g.high && nw_.lat * 1e5 > g.lat;
    }
    void leave_out_streets() {
        CGContextAddRect(g_, CGRectMake(-50, -50, b_.w + 100, b_.h + 100));
        for (const Streets::File* f : detailed_) {
            const auto& g = f->grid(true);
            const auto* at = reinterpret_cast<const uint32_t*>(&g + 1);
            for (uint32_t j = 0; j < g.h; ++j)
                for (uint32_t i = 0; i < g.w; ++i) {
                    if (at[j * g.w + i + 1] == at[j * g.w + i]) continue;
                    const Place sw{(g.lat + static_cast<double>(j) * g.high) / 1e5, (g.lon + static_cast<double>(i) * g.wide) / 1e5};
                    const Place ne{sw.lat + g.high / 1e5, sw.lon + g.wide / 1e5};
                    if (ne.lat < se_.lat || sw.lat > nw_.lat || ne.lon < nw_.lon || sw.lon > se_.lon) continue;
                    CGContextAddRect(g_, CGRectMake(v_.x(sw), v_.y(ne), v_.x(ne) - v_.x(sw), v_.y(sw) - v_.y(ne)));
                }
        }
        CGContextEOClip(g_);
    }
    void trace(CGMutablePathRef p, Bytes& in, const Frame& at, float skip) {
        int x = 0, y = 0;
        Canvas::Point last{};
        for (unsigned n = in.count(), k = 0; k < n; ++k) {
            x += in.step(), y += in.step();
            const Canvas::Point q = at.at(x, y);
            if (k && k + 1 < n && std::fabs(q.x - last.x) < skip && std::fabs(q.y - last.y) < skip) continue;
            if (k) CGPathAddLineToPoint(p, nullptr, q.x, q.y);
            else CGPathMoveToPoint(p, nullptr, q.x, q.y);
            last = q;
        }
    }
    struct Work {
        unsigned count;
        Bytes bytes;
        int lon, lat;
    };
    // As Streets::draw: one layer after the other over all tiles.
    void streets(const Streets::File& f) {
        std::vector<Work> work[kKinds];
        Streets::visit(f, v_.km <= 14, {se_.lat, nw_.lon}, {nw_.lat, se_.lon}, [&](int kind, unsigned count, Bytes p, int lon, int lat) {
            if (v_.km <= kLooks[kind].from_km && kind != kSpots) work[kind].push_back({count, p, lon, lat});
        });
        const double metre = 1 / (b_.per * 1000);
        for (int kind : {kForest, kGreen, kWater, kBlocks, kBuildings}) {
            fill(kLooks[kind].ink);
            for (const Work& w : work[kind]) {
                const Frame at(v_, w.lon, w.lat);
                Bytes p = w.bytes;
                CGMutablePathRef path = CGPathCreateMutable();
                int x = 0, y = 0;
                for (unsigned i = 0; i < w.count; ++i) {
                    if (kind != kBlocks) {
                        // Each shape by itself: two that overlap are not a hole.
                        for (unsigned rings = p.count(); rings; --rings) trace(path, p, at, 0.4f), CGPathCloseSubpath(path);
                        CGContextAddPath(g_, path), CGContextEOFillPath(g_);
                        CGPathRelease(path);
                        path = CGPathCreateMutable();
                        continue;
                    }
                    x += p.step(), y += p.step();
                    const double half = p.p[0] * metre / 2, side = p.p[1] * metre / 2, turn = p.p[2] * 0.0174533;
                    p.p += 3;
                    const Canvas::Point m = at.at(x, y);
                    const double ax = std::cos(turn) * half, ay = -std::sin(turn) * half, bx = std::sin(turn) * side, by = std::cos(turn) * side;
                    const CGPoint corner[] = {{m.x + ax + bx, m.y + ay + by}, {m.x + ax - bx, m.y + ay - by}, {m.x - ax - bx, m.y - ay - by}, {m.x - ax + bx, m.y - ay + by}};
                    CGPathAddLines(path, nullptr, corner, 4), CGPathCloseSubpath(path);
                }
                if (kind == kBlocks) CGContextAddPath(g_, path), CGContextFillPath(g_);
                CGPathRelease(path);
            }
            if (stop_()) return;
        }
        auto lines = [&](int kind, double wide, Rgb ink) {
            stroke(ink, wide);
            for (const Work& w : work[kind]) {
                const Frame at(v_, w.lon, w.lat);
                Bytes p = w.bytes;
                for (unsigned i = 0; i < w.count; ++i) {
                    p.count();  // its name
                    CGMutablePathRef path = CGPathCreateMutable();
                    trace(path, p, at, 0.6f);
                    CGContextAddPath(g_, path), CGContextStrokePath(g_);
                    CGPathRelease(path);
                }
            }
        };
        for (int kind : {kStream, kRiver, kPath, kTrack}) lines(kind, wide_of(kind, v_), kLooks[kind].ink);
        if (stop_()) return;
        if (v_.km < 3.5)
            for (int kind = kService; kind <= kMotorway; ++kind) lines(kind, wide_of(kind, v_) + 2, kEdge);
        for (int kind = kService; kind <= kTram; ++kind) {
            const bool faint = kind <= kStreet && v_.km > 5;
            lines(kind, wide_of(kind, v_), faint ? half_way(kLooks[kind].ink) : kLooks[kind].ink);
            if (stop_()) return;
        }
    }
    static Rgb half_way(Rgb c) {  // towards the ground, as 150 of 255 over it
        Rgb o = 0;
        for (int s = 0; s <= 16; s += 8) o |= (((c >> s & 255) * 150 + (kGround >> s & 255) * 105) / 255) << s;
        return o;
    }

    // ---- names, wherever there is still room

    CTFontRef font(double size, bool bold) {
        CTFontRef& f = fonts_[{size, bold}];
        if (!f) f = CTFontCreateUIFontForLanguage(bold ? kCTFontUIFontEmphasizedSystem : kCTFontUIFontSystem, size, nullptr);
        return f;
    }
    bool place(const std::string& s, double x, double y, double size, bool bold, Rgb ink, bool centred) {
        if (s.empty()) return true;
        CFStringRef text = CFStringCreateWithBytes(nullptr, reinterpret_cast<const UInt8*>(s.data()), static_cast<CFIndex>(s.size()), kCFStringEncodingUTF8, false);
        if (!text) return true;
        const void* keys[] = {kCTFontAttributeName, kCTForegroundColorFromContextAttributeName};
        const void* values[] = {font(size, bold), kCFBooleanTrue};
        CFDictionaryRef how = CFDictionaryCreate(nullptr, keys, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFAttributedStringRef a = CFAttributedStringCreate(nullptr, text, how);
        CTLineRef line = CTLineCreateWithAttributedString(a);
        const double wide = CTLineGetTypographicBounds(line, nullptr, nullptr, nullptr), left = centred ? x - wide / 2 : x;
        const Spread box{left - 6, y - size * 0.8, left + wide + 6, y + size * 0.8};
        const bool room = box.x0 > 0 && box.x1 < b_.w && box.y0 > 0 && box.y1 < b_.h && std::none_of(taken_.begin(), taken_.end(), [&](const Spread& o) { return box.meets(o); });
        if (room) {
            taken_.push_back(box);
            CGContextSetTextMatrix(g_, CGAffineTransformMakeScale(1, -1));
            stroke(kEdge, 3);
            CGContextSetTextDrawingMode(g_, kCGTextStroke);
            CGContextSetTextPosition(g_, left, y + size * 0.36);
            CTLineDraw(line, g_);
            CGContextSetTextDrawingMode(g_, kCGTextFill);
            fill(ink);
            CGContextSetTextPosition(g_, left, y + size * 0.36);
            CTLineDraw(line, g_);
        }
        CFRelease(line), CFRelease(a), CFRelease(how), CFRelease(text);
        return room;
    }
    double share() const { return b_.w * b_.h / (320. * 130); }  // of the small screen's map

    void towns() {
        const auto* t = map_.rows<MapData::TownRow>(MapData::kTowns);
        const size_t most = taken_.size() + static_cast<size_t>(6 * share());
        int misses = 0;
        for (uint32_t i = 0; i < map_.part(MapData::kTowns).count && taken_.size() < most && misses < 4000; ++i) {
            if (v_.km > 800 && t[i].hundreds < v_.km / 2) break;  // from far away only the cities
            const Place at{t[i].lat / 1e4, t[i].lon / 1e4};
            if (at.lat > nw_.lat || at.lat < se_.lat || at.lon < nw_.lon || at.lon > se_.lon) continue;
            const double x = v_.x(at), y = v_.y(at);
            const bool city = t[i].hundreds >= 1000;
            if (!place(map_.town(t[i]).name, x + 6, y, city ? 13 : 11.5, city, detailed_.empty() ? city ? 0xAEB7D8 : 0x8A94BA : 0xD5DBF0, false)) {
                ++misses;
                continue;
            }
            fill(0x8A94BA);
            CGContextFillEllipseInRect(g_, CGRectMake(x - 2, y - 2, 4, 4));
        }
    }

    // As Streets::draw_names: the longest stretch that can be seen carries the name.
    void street_names(const Streets::File& f) {
        if (v_.km > 14) return;
        struct Label {
            int kind;
            double length{0};
            Canvas::Point at{};
        };
        struct Mark {
            int kind;
            uint32_t name;
            Canvas::Point at;
        };
        std::map<uint32_t, Label> roads;
        std::vector<Mark> marks;
        const float w = static_cast<float>(b_.w), h = static_cast<float>(b_.h);
        Streets::visit(f, true, {se_.lat, nw_.lon}, {nw_.lat, se_.lon}, [&](int kind, unsigned count, Bytes p, int lon, int lat) {
            const Frame at(v_, lon, lat);
            if (kind == kSpots) {
                for (unsigned i = 0; i < count; ++i) {
                    const int what = *p.p++;
                    const uint32_t name = p.count();
                    const int x = p.step(), y = p.step();
                    const Canvas::Point q = at.at(x, y);
                    if (what < kSpotKinds && v_.km <= kSpotFrom[what] && q.x > 4 && q.x < w - 4 && q.y > 4 && q.y < h - 4) marks.push_back({what, name, q});
                }
                return;
            }
            const bool wanted = kind == kRiver ? v_.km < 6 : kind >= kStreet && kind <= kMotorway ? v_.km < (kind == kStreet ? 2.2 : kind <= kSecondary ? 4 : 7) : (kind == kService || kind == kPath) && v_.km < 0.8;
            if (!wanted) return;
            for (unsigned i = 0; i < count; ++i) {
                const uint32_t name = p.count();
                double best = 0, run = 0;
                Canvas::Point last{}, mid{}, start{};
                int x = 0, y = 0;
                for (unsigned n = p.count(), k = 0; k < n; ++k) {
                    x += p.step(), y += p.step();
                    const Canvas::Point q = at.at(x, y);
                    if (q.x < 6 || q.x > w - 6 || q.y < 6 || q.y > h - 6) run = 0;
                    else if (run == 0) run = 0.01, start = q;
                    else run += std::hypot(q.x - last.x, q.y - last.y);
                    if (run > best) best = run, mid = {(start.x + q.x) / 2, (start.y + q.y) / 2};
                    last = q;
                }
                if (!name || best < 12) continue;
                Label& l = roads[name];
                if (best > l.length) l = {kind, best, mid};
            }
        });
        std::sort(marks.begin(), marks.end(), [](const Mark& a, const Mark& b) { return a.kind < b.kind; });
        const double most = 6 * share();
        std::vector<Mark> kept;
        for (const Mark& m : marks) {
            const Spread box{m.at.x - 7., m.at.y - 7., m.at.x + 7., m.at.y + 7.};
            if (static_cast<double>(kept.size()) > most || std::any_of(taken_.begin(), taken_.end(), [&](const Spread& o) { return box.meets(o); })) continue;
            taken_.push_back(box);
            kept.push_back(m);
            spot(m.kind, m.at.x, m.at.y);
        }
        std::vector<std::pair<uint32_t, Label>> order(roads.begin(), roads.end());
        auto worth = [](const Label& l) { return std::min<int>(l.kind, kTertiary) * 60 + l.length; };
        std::sort(order.begin(), order.end(), [&](const auto& a, const auto& b) { return worth(a.second) > worth(b.second); });
        double shown = 0;
        for (const auto& [name, l] : order) {
            if (shown >= most) break;
            shown += place(f.name(name), l.at.x, l.at.y, 11, l.kind > kStreet, l.kind == kRiver ? 0x6FA8DC : l.kind > kStreet ? 0xE9E2CC : 0xC3CBE6, true);
        }
        for (const Mark& m : kept)
            if (v_.km <= kSpotName[m.kind]) place(f.name(m.name), m.at.x, m.at.y + 14, 10.5, false, m.kind == kMast ? 0xFF8FA3 : 0x98A2C8, true);
    }

    void dot(double x, double y, double r, Rgb c) { fill(c), CGContextFillEllipseInRect(g_, CGRectMake(x - r, y - r, 2 * r, 2 * r)); }
    void bar(double x0, double y0, double x1, double y1, double wide, Rgb c) {
        stroke(c, wide);
        CGContextMoveToPoint(g_, x0, y0), CGContextAddLineToPoint(g_, x1, y1), CGContextStrokePath(g_);
    }
    void spot(int kind, double x, double y) {  // as draw_spot
        switch (kind) {
            case kMast:
                dot(x, y, 6.5, kEdge);
                bar(x - 3.5, y + 4.5, x, y - 3.5, 1.4, 0xFF8FA3), bar(x + 3.5, y + 4.5, x, y - 3.5, 1.4, 0xFF8FA3), bar(x - 2.2, y + 1.2, x + 2.2, y + 1.2, 1.1, 0xFF8FA3);
                dot(x, y - 4, 1.5, 0xFFFFFF);
                break;
            case kPeak:
                fill(0x9AA3C4);
                CGContextMoveToPoint(g_, x - 4.5, y + 3.5), CGContextAddLineToPoint(g_, x, y - 4.5), CGContextAddLineToPoint(g_, x + 4.5, y + 3.5), CGContextClosePath(g_), CGContextFillPath(g_);
                break;
            case kHospital: dot(x, y, 6, 0xD9536B), bar(x - 3, y, x + 3, y, 1.8, 0xFFFFFF), bar(x, y - 3, x, y + 3, 1.8, 0xFFFFFF); break;
            case kChurch: bar(x, y - 4.5, x, y + 4.5, 1.5, 0xB9A7E8), bar(x - 3, y - 1.6, x + 3, y - 1.6, 1.5, 0xB9A7E8); break;
            case kMosque: dot(x, y, 4.4, 0xB9A7E8), dot(x + 2, y - 0.7, 3.5, kEdge); break;
            default: dot(x, y, 4.4, kEdge), dot(x, y, 3.2, kind == kFuel ? 0xE0A040 : kind == kSchool ? 0x6BB7E8 : kind == kStation ? 0xE6E9F5 : 0x4FA37C);
        }
    }

    const BigView b_;
    const MapData& map_;
    const Streets& streets_;
    const std::function<bool()>& stop_;
    CGContextRef g_{nullptr};
    MapView v_;
    Place nw_, se_;
    std::vector<const Streets::File*> detailed_;
    std::vector<Spread> taken_;
    std::map<std::pair<double, bool>, CTFontRef> fonts_;
};
}  // namespace

CGImageRef BigMap::draw(const BigView& v, const std::function<bool()>& stop) const { return Painter(v, files_->map, files_->streets, stop).draw(); }
