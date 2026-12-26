#include "sharp.h"

#include <CoreText/CoreText.h>

#include <algorithm>
#include <cmath>
#include <cstring>

#include "font_data.h"

namespace {
constexpr uint16_t kBlank = 0xF81F;  // a pink that none of the screens use: nothing was drawn here
}

struct Sharp::Face {
    const Font* of;
    CTFontRef font;
    CGGlyph glyph[96];
    double wide[96], digit;
};

Sharp::~Sharp() {
    for (Face* f : faces_) {
        CFRelease(f->font);
        delete f;
    }
    if (g_) CGContextRelease(g_);
}

// As tools/bake_font.py made them.
const Sharp::Face& Sharp::face(const Font& f) {
    for (Face* x : faces_)
        if (x->of == &f) return *x;
    static const struct {
        const Font* of;
        const char* file;
        double size;
    } made[] = {{&font_tiny, "Montserrat-SemiBold.ttf", 9}, {&font_small, "Montserrat-SemiBold.ttf", 10}, {&font_body, "Montserrat-SemiBold.ttf", 12}, {&font_title, "Montserrat-Bold.ttf", 15},
                {&font_head, "Montserrat-Bold.ttf", 20}, {&font_hero, "Montserrat-Bold.ttf", 26}, {&font_huge, "Montserrat-Bold.ttf", 32}, {&font_pill, "Montserrat-Bold.ttf", 9},
                {&font_mono, "DejaVuSansMono-Bold-subset.ttf", 11}, {&font_dial, "DejaVuSansMono-Bold-subset.ttf", 14}, {&font_freq, "DejaVuSansMono-Bold-subset.ttf", 24}};
    std::string file = "Montserrat-SemiBold.ttf";
    double size = f.height / 1.25;  // one this app has not met yet
    for (const auto& m : made)
        if (m.of == &f) file = m.file, size = m.size;
    Face* o = new Face{&f, nullptr, {}, {}, 0};
    const std::string path = folder_ + "/" + file;
    if (CGDataProviderRef from = CGDataProviderCreateWithFilename(path.c_str())) {
        if (CGFontRef cg = CGFontCreateWithDataProvider(from)) {
            o->font = CTFontCreateWithGraphicsFont(cg, size, nullptr, nullptr);
            CGFontRelease(cg);
        }
        CGDataProviderRelease(from);
    }
    if (!o->font) o->font = CTFontCreateUIFontForLanguage(kCTFontUIFontEmphasizedSystem, size, nullptr);
    UniChar ch[96];
    for (int i = 0; i < 96; ++i) ch[i] = i == 95 ? 0xB0 : static_cast<UniChar>(32 + i);
    CTFontGetGlyphsForCharacters(o->font, ch, o->glyph, 96);
    CGSize s[96];
    CTFontGetAdvancesForGlyphs(o->font, kCTFontOrientationHorizontal, o->glyph, s, 96);
    for (int i = 0; i < 96; ++i) o->wide[i] = s[i].width;
    for (int i = '0' - 32; i <= '9' - 32; ++i) o->digit = std::max(o->digit, o->wide[i]);
    faces_.push_back(o);
    return *o;
}

void Sharp::begin(Canvas& c, double scale) {
    if (!g_ || scale != scale_) {
        if (g_) CGContextRelease(g_);
        scale_ = scale;
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        g_ = CGBitmapContextCreate(nullptr, static_cast<size_t>(Canvas::W * scale), static_cast<size_t>(Canvas::H * scale), 8, 0, space, static_cast<uint32_t>(kCGImageAlphaPremultipliedFirst) | static_cast<uint32_t>(kCGBitmapByteOrder32Little));
        CGColorSpaceRelease(space);
        CGContextSetLineCap(g_, kCGLineCapRound);
        CGContextSetLineJoin(g_, kCGLineJoinRound);
        CGContextSetShouldSmoothFonts(g_, false);
        CGContextTranslateCTM(g_, 0, Canvas::H * scale);
        CGContextScaleCTM(g_, scale, -scale);
        CGContextSetTextMatrix(g_, CGAffineTransformMakeScale(1, -1));
    }
    if (blank_.empty()) blank_.assign(static_cast<size_t>(Canvas::W * Canvas::H), kBlank);
    of_ = &c;
    c.px = blank_;
    CGContextSaveGState(g_);
    c.finer = this;
}

CGImageRef Sharp::end(int top, int bottom) {
    pixels();
    of_->finer = nullptr;
    of_ = nullptr;
    CGContextRestoreGState(g_);
    CGImageRef all = CGBitmapContextCreateImage(g_);
    if (top <= 0 && bottom >= Canvas::H) return all;
    CGImageRef part = CGImageCreateWithImageInRect(all, CGRectMake(0, std::round(top * scale_), CGBitmapContextGetWidth(g_), std::round((bottom - top) * scale_)));
    CGImageRelease(all);
    return part;
}

void Sharp::ink(Rgb c, int alpha) {
    pixels();
    const double a = std::clamp(alpha, 0, 255) / 255.;
    CGContextSetRGBFillColor(g_, (c >> 16 & 255) / 255., (c >> 8 & 255) / 255., (c & 255) / 255., a);
    CGContextSetRGBStrokeColor(g_, (c >> 16 & 255) / 255., (c >> 8 & 255) / 255., (c & 255) / 255., a);
}

// Waterfalls and pictures go straight into the canvas. They are laid down where they came in the order of things.
void Sharp::pixels() {
    if (std::memcmp(of_->px.data(), blank_.data(), blank_.size() * 2) == 0) return;
    std::vector<uint32_t> v(blank_.size());
    for (size_t i = 0; i < v.size(); ++i) {
        const uint32_t p = of_->px[i], r = p >> 11, g = p >> 5 & 63, b = p & 31;
        if (p != kBlank) v[i] = 0xFF000000u | (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | (b << 3 | b >> 2);
    }
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef small = CGBitmapContextCreate(v.data(), Canvas::W, Canvas::H, 8, Canvas::W * 4, space, static_cast<uint32_t>(kCGImageAlphaPremultipliedFirst) | static_cast<uint32_t>(kCGBitmapByteOrder32Little));
    CGColorSpaceRelease(space);
    CGImageRef image = CGBitmapContextCreateImage(small);
    CGContextRelease(small);
    CGContextSaveGState(g_);
    CGContextSetInterpolationQuality(g_, kCGInterpolationNone);
    CGContextTranslateCTM(g_, 0, Canvas::H);
    CGContextScaleCTM(g_, 1, -1);
    CGContextDrawImage(g_, CGRectMake(0, 0, Canvas::W, Canvas::H), image);
    CGContextRestoreGState(g_);
    CGImageRelease(image);
    of_->px = blank_;
}

void Sharp::clear(Rgb c) {
    ink(c, 255);
    CGContextFillRect(g_, CGRectMake(0, 0, Canvas::W, Canvas::H));
}

void Sharp::clip(int x0, int x1) {
    pixels();
    CGContextRestoreGState(g_);
    CGContextSaveGState(g_);
    if (x0 > 0 || x1 < Canvas::W) CGContextClipToRect(g_, CGRectMake(x0, 0, std::max(0, x1 - x0), Canvas::H));
}

void Sharp::rect(int x, int y, int w, int h, int r, Rgb c, int alpha) {
    if (w <= 0 || h <= 0 || alpha <= 0) return;
    ink(c, alpha);
    const CGRect box = CGRectMake(x, y, w, h);
    if (r <= 0) return CGContextFillRect(g_, box);
    const double round = std::min({static_cast<double>(r), w / 2., h / 2.});
    CGPathRef p = CGPathCreateWithRoundedRect(box, round, round, nullptr);
    CGContextAddPath(g_, p);
    CGContextFillPath(g_);
    CGPathRelease(p);
}

void Sharp::line(float x0, float y0, float x1, float y1, float thick, Rgb c, int alpha) {
    if (thick <= 0 || alpha <= 0) return;
    ink(c, alpha);
    if (x0 == x1 && y0 == y1) return CGContextFillEllipseInRect(g_, CGRectMake(x0 - thick / 2, y0 - thick / 2, thick, thick));
    CGContextSetLineWidth(g_, thick);
    CGContextMoveToPoint(g_, x0, y0);
    CGContextAddLineToPoint(g_, x1, y1);
    CGContextStrokePath(g_);
}

void Sharp::ring(float cx, float cy, float r, float thick, Rgb c, int alpha) {
    if (r <= 0 || alpha <= 0) return;
    ink(c, alpha);
    CGContextSetLineWidth(g_, thick);
    CGContextStrokeEllipseInRect(g_, CGRectMake(cx - r, cy - r, 2 * r, 2 * r));
}

void Sharp::fill(const std::vector<Canvas::Point>& p, Rgb c, int alpha) {
    ink(c, alpha);
    CGContextMoveToPoint(g_, p[0].x, p[0].y);
    for (size_t i = 1; i < p.size(); ++i) CGContextAddLineToPoint(g_, p[i].x, p[i].y);
    CGContextClosePath(g_);
    CGContextEOFillPath(g_);
}

// Each word starts where the original puts it, so everything still fits. Within a word the letters
// stand at their true distances, evened out to the original's width.
void Sharp::text(const Font& f, int x, int y, const std::string& s, Rgb c) {
    ink(c, 255);
    const Face& face = this->face(f);
    const double base = y + f.ascent;
    std::vector<CGGlyph> glyphs;
    std::vector<CGPoint> at;
    for (size_t i = 0; i < s.size();) {
        const unsigned ch = static_cast<unsigned char>(s[i]);
        if (ch >= 1 && ch <= 5) {  // the original's small pictures of keys
            const double mid = base - 4;
            if (ch == 5) {
                CGContextSetLineWidth(g_, 1.1);
                CGContextMoveToPoint(g_, x + 6.5, mid - 3.5), CGContextAddLineToPoint(g_, x + 6.5, mid + 0.5), CGContextAddLineToPoint(g_, x + 2.5, mid + 0.5);
                CGContextStrokePath(g_);
                CGContextMoveToPoint(g_, x + 0.8, mid + 0.5), CGContextAddLineToPoint(g_, x + 4, mid - 2), CGContextAddLineToPoint(g_, x + 4, mid + 3);
            } else {
                static const double tip[4][6] = {{0, 2, 7, 2, 3.5, -2}, {0, -1, 7, -1, 3.5, 3}, {5, -3, 5, 4, 1, 0.5}, {1, -3, 1, 4, 5, 0.5}};
                const double* t = tip[ch - 1];
                CGContextMoveToPoint(g_, x + t[0], mid + t[1]), CGContextAddLineToPoint(g_, x + t[2], mid + t[3]), CGContextAddLineToPoint(g_, x + t[4], mid + t[5]);
            }
            CGContextClosePath(g_);
            CGContextFillPath(g_);
            x += Canvas::width(f, s.substr(i, 1));
            ++i;
            continue;
        }
        size_t end = i + 1;
        if (ch > 32) while (end < s.size() && static_cast<unsigned char>(s[end]) > 32) ++end;
        const std::string word = s.substr(i, end - i);
        const int room = Canvas::width(f, word);
        double wide = 0;
        int n = 0;
        auto digit = [](unsigned c) { return c >= '0' && c <= '9'; };
        for (char k : word)
            if (const unsigned u = static_cast<unsigned char>(k); u > 32 && u < 128) wide += digit(u) ? face.digit : face.wide[u - 32], ++n;
        double px = x;
        for (char k : word) {
            const unsigned u = static_cast<unsigned char>(k);
            if (u <= 32 || u > 127) continue;
            const double own = face.wide[u - 32], step = digit(u) ? face.digit : own;
            glyphs.push_back(face.glyph[u - 32]);
            at.push_back(CGPointMake(px + (step - own) / 2, base));
            px += step + (room - wide) / n;
        }
        x += room;
        i = end;
    }
    if (glyphs.empty()) return;
    CGContextSaveGState(g_);
    // Positions are taken in the text's own space, where up is up.
    CGContextTranslateCTM(g_, 0, 0);
    CGContextSetTextMatrix(g_, CGAffineTransformMakeScale(1, -1));
    for (CGPoint& p : at) p.y = -p.y;
    CTFontDrawGlyphs(face.font, glyphs.data(), at.data(), glyphs.size(), g_);
    CGContextRestoreGState(g_);
}
