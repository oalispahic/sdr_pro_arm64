// What Radio.mm and More.mm share: the original's interface class, opened up, and turning its texts and
// colours into the Mac's.
#pragma once
// These files stand in for the drawing half of Ui, so they need to see inside it. Everything ui.h
// itself includes comes first, so that only Ui is opened up.
#include <deque>
#include <future>
#include <map>
#include <string>
#include <vector>
#include "bandplan.h"
#include "cliplog.h"
#include "deep.h"
#include "engine.h"
#include "friends.h"
#include "geo.h"
#include "gfx.h"
#include "history.h"
#include "lessons.h"
#include "listen.h"
#include "morse.h"
#include "msglog.h"
#include "pairs.h"
#include "platform.h"
#include "stations.h"
#include "stats.h"
#include "store.h"
#include "streets.h"
#include "wanted.h"
#include "sound.h"
#include "ui_kit.h"
#include <sys/stat.h>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <dirent.h>
#define private public
#include "ui.h"
#undef private

#import "Radio.h"

@interface SDRRadio (Inside)
@property(readonly) Ui& ui;
@property(readonly) Canvas& canvas;
@end

// The original's texts use a few control characters for its own key symbols, and 127 for degrees.
inline NSString* str(const std::string& s) {
    std::string t;
    for (char c : s) {
        switch (c) {
            case 1: t += "\u25B2"; break;
            case 2: t += "\u25BC"; break;
            case 3: t += "\u25C0"; break;
            case 4: t += "\u25B6"; break;
            case 5: t += "\u21A9"; break;
            case 127: t += "\u00B0"; break;
            default: t += c;
        }
    }
    NSString* n = [NSString stringWithUTF8String:t.c_str()];
    return n ?: [[NSString alloc] initWithBytes:t.data() length:t.size() encoding:NSISOLatin1StringEncoding] ?: @"";
}

inline SDRFact* fact(const std::string& title, const std::string& text) {
    SDRFact* f = [SDRFact new];
    f.title = str(title);
    f.text = str(text);
    return f;
}

inline NSData* floats(const std::vector<float>& v) { return [NSData dataWithBytes:v.data() length:v.size() * sizeof(float)]; }

inline std::string clock_text(long when, const char* same_day, const char* other) {
    const std::time_t t = when, now = std::time(nullptr);
    const std::tm then = *std::localtime(&t), today = *std::localtime(&now);
    char b[32];
    std::strftime(b, sizeof b, then.tm_yday == today.tm_yday && then.tm_year == today.tm_year ? same_day : other, &then);
    return b;
}

inline SDRInk ink_of(Rgb c) {
    switch (c) {
        case kDim: return SDRInkDim;
        case kAmber: return SDRInkAmber;
        case kRose: return SDRInkRose;
        case kMint: return SDRInkMint;
        case kSky: return SDRInkSky;
        case kViolet: return SDRInkViolet;
        case kCoral: return SDRInkCoral;
        case kTeal: return SDRInkTeal;
        default: return SDRInkText;
    }
}

// Red, green and blue in turn, as a picture. The caller releases it.
inline CGImageRef image(const std::vector<uint8_t>& rgb, int w, int h) {
    if (w <= 0 || h <= 0 || rgb.size() < static_cast<size_t>(w) * static_cast<size_t>(h) * 3) return nullptr;
    CFDataRef data = CFDataCreate(nullptr, rgb.data(), static_cast<CFIndex>(w) * h * 3);
    CGDataProviderRef from = CGDataProviderCreateWithCFData(data);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGImageRef out = CGImageCreate(static_cast<size_t>(w), static_cast<size_t>(h), 8, 24, static_cast<size_t>(w) * 3, space, kCGBitmapByteOrderDefault | static_cast<uint32_t>(kCGImageAlphaNone), from, nullptr, true, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(from);
    CFRelease(data);
    return out;
}
