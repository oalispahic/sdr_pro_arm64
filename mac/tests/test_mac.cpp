// Tests of the Mac's own parts: the USB receiver code against a pretend librtlsdr, the picture for
// the large screen, and the sound. Without arguments it lists their names.
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <rtl-sdr.h>
#include <thread>
#include <unistd.h>

#include <fstream>

#include "big_map.h"
#include "sharp.h"
#include "bandplan.h"
#include "display_tap.h"
#include "rtlsdr_source.h"
#include "source.h"

static int failures = 0;
static void check(bool ok, const char* what) {
    std::printf("%s  %s\n", ok ? "ok    " : "FAILED", what);
    failures += !ok;
}
static void nap(int ms) { std::this_thread::sleep_for(std::chrono::milliseconds(ms)); }

// ---- a pretend dongle

struct rtlsdr_dev {
    int dummy;
};
static struct {
    rtlsdr_dev dev{};
    std::atomic<int> count{1}, tuner{RTLSDR_TUNER_R820T}, gain{-1}, manual{-1}, bias{0}, direct{0}, opened{0}, stall{0};
    std::atomic<bool> cancel{false}, unplugged{false}, busy{false};
    std::atomic<uint32_t> hz{0}, rate{0};
    std::atomic<double> antenna{20};  // strength before the gain, 127 is full scale
    const char *maker{"Realtek"}, *product{"RTL2838UHIDIR"};
} fake;

static const int kGains[] = {-99, -40, 71, 179, 192};
extern "C" {
uint32_t rtlsdr_get_device_count(void) { return static_cast<uint32_t>(fake.count.load()); }
int rtlsdr_open(rtlsdr_dev_t** d, uint32_t) {
    if (fake.busy) return -6;
    *d = &fake.dev;
    ++fake.opened;
    fake.cancel = false;
    return 0;
}
int rtlsdr_close(rtlsdr_dev_t*) { return --fake.opened, 0; }
enum rtlsdr_tuner rtlsdr_get_tuner_type(rtlsdr_dev_t*) { return static_cast<rtlsdr_tuner>(fake.tuner.load()); }
int rtlsdr_get_usb_strings(rtlsdr_dev_t*, char* m, char* p, char* s) { return std::strcpy(m, fake.maker), std::strcpy(p, fake.product), std::strcpy(s, "1"), 0; }
int rtlsdr_set_sample_rate(rtlsdr_dev_t*, uint32_t r) { return fake.rate = r, 0; }
int rtlsdr_set_agc_mode(rtlsdr_dev_t*, int) { return 0; }
int rtlsdr_get_tuner_gains(rtlsdr_dev_t*, int* g) {
    if (g) std::memcpy(g, kGains, sizeof kGains);
    return 5;
}
int rtlsdr_reset_buffer(rtlsdr_dev_t*) { return 0; }
int rtlsdr_cancel_async(rtlsdr_dev_t*) { return fake.cancel = true, 0; }
int rtlsdr_set_center_freq(rtlsdr_dev_t*, uint32_t f) { return fake.hz = f, 0; }
int rtlsdr_set_direct_sampling(rtlsdr_dev_t*, int on) { return fake.direct = on, 0; }
int rtlsdr_set_bias_tee(rtlsdr_dev_t*, int on) { return fake.bias = on, 0; }
int rtlsdr_set_tuner_gain_mode(rtlsdr_dev_t*, int m) { return fake.manual = m, 0; }
int rtlsdr_set_tuner_gain(rtlsdr_dev_t*, int g) { return fake.gain = g, 0; }
int rtlsdr_read_async(rtlsdr_dev_t*, rtlsdr_read_async_cb_t cb, void* ctx, uint32_t, uint32_t len) {
    std::vector<unsigned char> b(len);
    auto next = std::chrono::steady_clock::now();
    while (!fake.cancel && !fake.unplugged) {
        const double level = fake.antenna * (fake.gain > -1000 ? std::pow(10, fake.gain / 200.) : 1);
        // The first two bytes tell which frequency this block was taken on.
        for (size_t i = 0; i < len; ++i) b[i] = static_cast<unsigned char>(std::lround(std::max(0., std::min(255., 127.5 + level * std::sin(static_cast<double>(i) * 0.1)))));
        b[0] = static_cast<unsigned char>(fake.hz / 1000000 & 255);
        next += std::chrono::microseconds(static_cast<int>(len / 2 / 2.4));
        std::this_thread::sleep_until(next);
        if (fake.stall) nap(fake.stall.exchange(0));  // the blocks of that time never come
        cb(b.data(), len, ctx);
        if (std::chrono::steady_clock::now() > next + std::chrono::milliseconds(50)) next = std::chrono::steady_clock::now();
    }
    return 0;
}
}

static bool take(Source& s, std::vector<uint8_t>& iq) {
    bool late = true;
    for (int i = 0; late && i < 10; ++i)
        if (!s.read(iq, late)) return false;
    return !late;
}

static void test_dongle() {
    std::string error;
    fake.count = 0;
    check(!open_rtlsdr_source(error) && !error.empty(), "no dongle: says so");
    fake.count = 1, fake.busy = true, error.clear();
    check(!open_rtlsdr_source(error) && error.find("another app") != std::string::npos, "a dongle in use by another app: says so");
    fake.busy = false;

    std::vector<uint8_t> iq;
    {
        auto s = open_rtlsdr_source(error);
        check(s != nullptr, "opens");
        if (!s) return;
        check(fake.rate == 2400000 && s->name().find("R820T") != std::string::npos, "sample rate and name");
        check(fake.manual == 0, "automatic gain is the tuner's own");
        check(Source::kMin == 24e6 && Source::kMax == 1766e6, "the range is the tuner's");
        bool right = true;
        for (int mhz : {97, 101, 145, 200, 98}) {
            right &= s->tune(mhz * 1e6);
            for (int i = 0; i < 3; ++i) right &= take(*s, iq) && iq.size() == 65536 && iq[0] == mhz;
        }
        check(right, "after tuning, only samples from the new frequency");
        for (int i = 0; i < 70; ++i) take(*s, iq);
        check(s->lost() == 0, "nothing counted as lost when nothing is");
        fake.stall = 200;
        for (int i = 0; i < 20; ++i) take(*s, iq);
        std::printf("        counted %llu\n", static_cast<unsigned long long>(s->lost()));
        check(s->lost() >= 8 && s->lost() <= 18, "a gap in the samples is counted");

        rtl_settings.gain = 70, ++rtl_settings.serial;
        take(*s, iq);
        check(fake.manual == 1 && fake.gain == 71 && rtl_info().gain == 71, "gain by hand takes the closest step");
        rtl_settings.bias = true, ++rtl_settings.serial;
        take(*s, iq);
        check(fake.bias == 1, "bias tee on");
        rtl_settings.direct = true, ++rtl_settings.serial;
        take(*s, iq);
        check(Source::kMin == Source::kLowest && !fake.direct, "short wave allowed, but not used up here");
        s->tune(7.1e6);
        check(fake.direct == 2, "short wave by the second input");
        s->tune(100e6);
        check(fake.direct == 0, "and back");
        fake.unplugged = true;
        bool alive = true, late;
        for (int i = 0; alive && i < 100; ++i) alive = s->read(iq, late);
        check(!alive, "unplugged: read says so");
    }
    check(fake.opened == 0 && fake.bias == 0, "closed, with the bias tee off");
    fake.unplugged = false;
    rtl_settings.gain = RtlSettings::kAuto, rtl_settings.bias = false, rtl_settings.direct = false;
    fake.maker = "RTLSDRBlog", fake.product = "Blog V4", fake.tuner = RTLSDR_TUNER_R828D;
    auto s = open_rtlsdr_source(error);
    check(s && s->tune(7.1e6) && fake.direct == 0 && Source::kMin == Source::kLowest, "a Blog V4 has short wave of its own");
}

static void test_every_tuner() {
    std::string error;
    for (int t : {RTLSDR_TUNER_E4000, RTLSDR_TUNER_FC0012, RTLSDR_TUNER_FC0013, RTLSDR_TUNER_FC2580, RTLSDR_TUNER_R820T, RTLSDR_TUNER_R828D}) {
        fake.tuner = t;
        auto s = open_rtlsdr_source(error);
        std::vector<uint8_t> iq;
        check(s && s->tune(200e6) && take(*s, iq) && Source::kMin < Source::kMax, s ? s->name().c_str() : error.c_str());
    }
    fake.tuner = RTLSDR_TUNER_UNKNOWN, error.clear();
    check(!open_rtlsdr_source(error) && !error.empty() && !fake.opened, "an unknown tuner: says so and lets go");
}

static void test_own_gain() {
    fake.tuner = RTLSDR_TUNER_FC0012;
    fake.antenna = 60;
    std::string error;
    auto s = open_rtlsdr_source(error);
    check(s && fake.gain == 192, "starts at the most");
    if (!s) return;
    std::vector<uint8_t> iq;
    s->tune(128e6);  // its mark in the samples is then a quiet one
    for (int i = 0; i < 40; ++i) take(*s, iq);
    std::printf("        gain %d\n", fake.gain.load());
    check(fake.gain == -40 || fake.gain == -99 || fake.gain == 71, "comes down when it overflows");
    const int low = fake.gain;
    fake.antenna = 1;
    for (int i = 0; i < 450; ++i) take(*s, iq);
    check(fake.gain > low, "and goes up again when it is quiet");
}

// ---- the picture

static void test_picture() {
    DisplayTap tap;
    const size_t n = 32768;
    std::vector<cf> x(n);
    unsigned seed = 1;
    auto noise = [&] { return (static_cast<float>((seed = seed * 1664525u + 1013904223u) >> 16) / 32768.f - 1) * 0.01f; };
    double phase = 0;
    const double centre = 100e6, off = 300e3;
    for (int block = 0; block < 60; ++block) {
        for (cf& v : x) {
            phase = std::fmod(phase + 2 * M_PI * off / Source::kRate, 2 * M_PI);
            v = cf(noise() + 0.003f * static_cast<float>(std::cos(phase)), noise() + 0.003f * static_cast<float>(std::sin(phase)));
        }
        tap.feed(x.data(), n, centre);
        nap(4);
    }
    nap(50);
    std::vector<float> l(1000), p(1000);
    check(tap.trace(centre - 1e6, centre + 1e6, 1000, l.data(), p.data()), "there is a picture");
    const int top = static_cast<int>(std::max_element(l.begin(), l.end()) - l.begin());
    std::printf("        top at %d, %.1f dB; elsewhere %.1f; one takes %.2f ms\n", top, l[static_cast<size_t>(top)], l[200], tap.ms());
    check(std::abs(top - 650) <= 1, "the carrier is where it should be");
    check(l[static_cast<size_t>(top)] > 20 && std::fabs(l[200]) < 6, "a line over a level floor");
    check(tap.ms() < 8, "quick enough");
    check(tap.trace(centre + 1.1e6, centre + 1.3e6, 100, l.data(), nullptr) && l[99] == DisplayTap::kNothing && l[0] > -50, "nothing outside the window");
    const uint64_t w = tap.written();
    check(w > 10 && tap.centres()[(w - 1) % DisplayTap::kRows] == centre, "the waterfall moves");
    if (!w) return;
    const uint8_t* row = tap.rows() + (w - 1) % DisplayTap::kRows * DisplayTap::kBins;
    const long bin = std::max_element(row, row + DisplayTap::kBins) - row;
    check(std::labs(bin - (32768 + std::lround(off / Source::kRate * 65536))) <= 1, "with the carrier in the same place");
}

static void test_bands() {
    bool ordered = true;
    for (const Band& b : bands()) ordered &= b.lo < b.hi && b.name && b.note;
    check(ordered, "every band makes sense");
    check(!std::strcmp(band_at(1090e6).name, band_at(1090.1e6).name) && band_at(7.1e6).hi < 10e6 && band_at(27.2e6).lo > 25e6, "the bands above and below the original's range are known");
    for (double f = Source::kLowest; f < Source::kHighest; f += 137e3) ordered &= band_at(f).name != nullptr;
    check(ordered, "every frequency has a band");
}

static void test_big_map() {
    BigMap map(std::ifstream("assets/map/map.bin") ? "assets/map" : "../assets/map");
    check(map.ready(), "the map files open");
    const auto began = std::chrono::steady_clock::now();
    for (double per : {0.0005, 0.004, 0.02, 0.1, 0.5, 5.}) {
        CGImageRef image = map.draw({43.85, 18.38, per, 1500, 1000, 1}, [] { return false; });
        check(image && CGImageGetWidth(image) == 1500 && CGImageGetHeight(image) == 1000, "draws near and far");
        if (image) CGImageRelease(image);
    }
    check(std::chrono::steady_clock::now() - began < std::chrono::seconds(8), "in good time");
    check(!map.draw({43.85, 18.38, 0.004, 1500, 1000, 1}, [] { return true; }), "gives up when told to");
    BigMap none("nowhere");
    CGImageRef sea = none.draw({0, 0, 1, 100, 100, 1}, [] { return false; });
    check(!none.ready() && sea, "without files there is only sea");
    if (sea) CGImageRelease(sea);
}

static void test_sharp() {
    Sharp pen("nowhere");  // the system's font then stands in
    Canvas c;
    CGImageRef all = pen.draw(c, 3, 0, Canvas::H, [](Canvas& x) {
        x.clear(0x102030);
        x.rect(10, 10, 20, 20, 0xFF0000);
        check(x.text(font_body, 5, 50, "Hello 12", 0xFFFFFF) == 5 + Canvas::width(font_body, "Hello 12"), "text says where it ends, as on the small screen");
        x.px[100 * Canvas::W + 100] = 0x07E0;  // as the waterfalls do
    });
    check(all && CGImageGetWidth(all) == 960 && CGImageGetHeight(all) == 510, "three times the size");
    if (all) {
        CFDataRef d = CGDataProviderCopyData(CGImageGetDataProvider(all));
        const size_t row = CGImageGetBytesPerRow(all);
        auto at = [&](size_t x, size_t y) { const uint8_t* p = CFDataGetBytePtr(d) + y * row + x * 4; return p[2] << 16 | p[1] << 8 | p[0]; };
        check(at(60, 60) == 0xFF0000 && at(200, 60) == 0x102030, "shapes are where they were drawn");
        check((at(301, 301) >> 8 & 255) > 200, "pixels written straight into the canvas show");
        CFRelease(d);
        CGImageRelease(all);
    }
    CGImageRef part = pen.draw(c, 3, 21, 154, [](Canvas& x) { x.clear(0); });
    check(part && CGImageGetHeight(part) == 399, "a part of the rows");
    if (part) CGImageRelease(part);
    check(!c.finer, "the canvas is its own again");
}

int main(int argc, char** argv) {
    const struct {
        const char* name;
        void (*run)();
    } all[] = {{"dongle", test_dongle}, {"every_tuner", test_every_tuner}, {"own_gain", test_own_gain}, {"picture", test_picture}, {"bands", test_bands}, {"big_map", test_big_map}, {"sharp", test_sharp}};
    for (const auto& t : all) {
        if (argc < 2) std::printf("%s\n", t.name);
        else if (!std::strcmp(argv[1], t.name)) return t.run(), failures != 0;
    }
    return argc < 2 ? 0 : 2;
}
