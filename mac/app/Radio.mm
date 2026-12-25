// See Radio.h. The original's interface logic is compiled in right here, so its tables and small
// helpers can be used as they are. Where it only draws, the same facts are put together below for
// the Mac interface to draw; each block says which drawing it follows.
// This file stands in for the drawing half of Ui, so it needs to see inside it. Everything ui.h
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
#include "../../src/ui.cpp"

#include "ui_tables.inc"

#include "audio_native.h"
#include "display_tap.h"
#include "radio_ids.h"
#include "rtlsdr_source.h"

#include <atomic>
#include <csignal>
#include <fstream>
#include <sstream>
#include <time.h>

#import "Radio.h"

long millis() {
    timespec t{};
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

#define EMPTY(name) \
    @implementation name \
    @end
EMPTY(SDRChip)
EMPTY(SDRTab)
EMPTY(SDRBanner)
EMPTY(SDRFact)
EMPTY(SDRHit)
EMPTY(SDRBand)
EMPTY(SDRSaved)
EMPTY(SDRMessage)
EMPTY(SDRClip)
EMPTY(SDRGroup)
EMPTY(SDROption)
EMPTY(SDRMark)
EMPTY(SDRIdentity)
EMPTY(SDRBusy)

namespace {
// The original's texts use a few control characters for its own key symbols, and 127 for degrees.
NSString* str(const std::string& s) {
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

NSArray<NSString*>* list(const char* const* names, int n) {
    NSMutableArray* a = [NSMutableArray array];
    for (int i = 0; i < n; ++i) [a addObject:str(names[i])];
    return a;
}

SDRFact* fact(const std::string& title, const std::string& text) {
    SDRFact* f = [SDRFact new];
    f.title = str(title);
    f.text = str(text);
    return f;
}

NSData* floats(const std::vector<float>& v) { return [NSData dataWithBytes:v.data() length:v.size() * sizeof(float)]; }

std::string clock_text(long when, const char* same_day, const char* other) {
    const std::time_t t = when, now = std::time(nullptr);
    const std::tm then = *std::localtime(&t), today = *std::localtime(&now);
    char b[32];
    std::strftime(b, sizeof b, then.tm_yday == today.tm_yday && then.tm_year == today.tm_year ? same_day : other, &then);
    return b;
}

// The small screen's 16-bit pixels as RGBA.
NSData* rgba(const Canvas& c) {
    NSMutableData* d = [NSMutableData dataWithLength:Canvas::W * Canvas::H * 4];
    uint8_t* o = static_cast<uint8_t*>(d.mutableBytes);
    for (uint16_t p : c.px) {
        const int r = p >> 11, g = p >> 5 & 63, b = p & 31;
        *o++ = static_cast<uint8_t>(r << 3 | r >> 2), *o++ = static_cast<uint8_t>(g << 2 | g >> 4), *o++ = static_cast<uint8_t>(b << 3 | b >> 2), *o++ = 255;
    }
    return d;
}

SDRInk ink_of(Rgb c) {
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

// As in logs.cpp: a ship goes by its name once that is known.
std::string sender(const Message& m) {
    if (m.kind == "Ship")
        if (const std::string n = read_ship(m.text).name; !n.empty()) return n;
    return m.from.empty() ? m.kind : m.from;
}

CGImageRef image(const std::vector<uint8_t>& rgb, int w, int h) {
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
}  // namespace

// Has the run of Ui's insides. Everything that touches them goes through here.
class MacUi {
public:
    using View = Ui::View;
    using Entry = Ui::Entry;
    static_assert(static_cast<int>(View::Explore) == SDRViewExplore && static_cast<int>(View::About) == SDRViewAbout && static_cast<int>(View::Log) == SDRViewLog &&
                      static_cast<int>(View::Learn) == SDRViewLearn && static_cast<int>(View::Friends) == SDRViewFriends,
                  "the list of screens in src/ui.h has changed: bring SDRView in Radio.h in line with it");
    static_assert(static_cast<int>(Entry::Pair) == SDREntryPair && static_cast<int>(Entry::ListName) == SDREntryListName && static_cast<int>(Entry::PlaceFar) == SDREntryPlaceFar,
                  "the kinds of entry in src/ui.h have changed: see SDREntry in Radio.h");

    Ui& u;
    explicit MacUi(Ui& ui) : u(ui) {}

    void key(char c) { u.key({Key::Char, c}); }
    void key(Key k) { u.key({k, 0}); }

    void show(View v) {
        u.entry_ = Entry::None;
        u.busy_card_ = false;
        u.sheet_ = false;
        u.reading_ = false;
        if (u.view_ == v) return;
        if (u.identifying_) u.stop_identify();
        // By way of the listening screen, and what opens each on the original: some of them set things up.
        if (u.view_ != View::Explore) u.go(View::Explore);
        switch (v) {
            case View::Discover: key('d'); break;
            case View::Bands: key('n'); break;
            case View::Saved: u.open_saved(); break;
            case View::Options: key('o'); break;
            case View::Help: u.help_page_ = 0, u.go(View::Help); break;
            case View::Data: u.go(View::Data); break;
            case View::Hunt: u.hunt_here(); break;
            case View::Log: u.open_log(0); break;
            case View::Sky: key('n'), key('w'); break;
            case View::Learn: u.open_learn(); break;
            case View::Map: u.open_map(); break;
            case View::Welcome: u.open_welcome(); break;
            case View::Scan: u.open_scan(); break;
            case View::Alerts: u.open_alerts(0); break;
            case View::Places: u.open_places(); break;
            case View::Past: u.open_past(); break;
            case View::Stats: u.open_stats(); break;
            case View::Lists: u.open_lists(); break;
            case View::Deep: u.open_deep(); break;
            case View::Friends: u.open_friends(); break;
            default: break;
        }
    }

    // head: one line about what is heard, for the kind of signal it is.
    std::string info() const {
        const Snapshot& s = u.snap_;
        const Settings& set = u.set_;
        if (set.mode == Mode::WFM && !trim(s.rds.text).empty()) return trim(s.rds.text);
        if (set.mode == Mode::WFM && s.rds.pty > 0) return rds_pty_name(s.rds.pty);
        if (!s.decoded.empty()) return s.decoded;
        switch (u.face()) {
            case Face::Dmr: {
                const Overs::Over* a = u.overs().live(0);
                if (!a) a = u.overs().live(1);
                if (a) return u.name_of(a->who) + " is talking";
                return u.raw_ ? "DMR" : !s.live.here ? "DMR channel" : s.live.repeater ? "Repeater" : "Straight from a radio";
            }
            case Face::Tetra: return u.raw_ ? "TETRA" : !s.tetra.here ? u.follow_main_ > 0 ? "Talking channel" : "Looking for the station" : s.tetra.main <= 0 ? "Base station" : s.tetra.is_main ? "Main channel" : "Talking channel";
            case Face::Fdma: return u.raw_ ? s.fdma.nxdn ? "NXDN" : "dPMR" : s.fdma.control ? "Trunked network" : "Digital voice";
            default: break;
        }
        if (set.mode == Mode::NFM && s.ctcss > 0) return fmt("tone %.1f Hz", s.ctcss);
        if (set.mode == Mode::NFM && s.dcs >= 0) return fmt("squelch code D%03.0f", s.dcs);
        if (s.watching) return (s.together ? "with " : s.on_watch ? "now on " : "swapping with ") + mhz(set.watch) + (s.watch_open ? " (talking)" : "");
        return band_at(set.freq).note;
    }

    // head: the pill with what the listening screen is for.
    SDRChip* kind() const {
        static const std::pair<const char*, Rgb> looks[] = {{"FM", kAmber}, {"VOICE", kMint}, {"AIR", kSky}, {"AIR DATA", kSky}, {"DMR", kViolet}, {"BALLOON", kMint}, {"SENSORS", kAmber}, {"DATA", kMint}, {"TETRA", kCoral}, {"dPMR", kTeal}, {"SHIPS", kSky}, {"PAGERS", kRose}};
        const Face f = u.face();
        auto look = looks[static_cast<int>(f)];
        if (f == Face::Fdma && u.snap_.fdma.nxdn) look.first = "NXDN";
        if ((f == Face::Dmr || f == Face::Tetra || f == Face::Fdma) && u.raw_) look = {"RAW", kRose};
        if (f == Face::Voice && u.set_.mode == Mode::CW) look.first = "MORSE";
        SDRChip* c = [SDRChip new];
        c.text = str(look.first);
        c.ink = ink_of(look.second);
        c.filled = YES;
        return c;
    }

    // head: the badges, and the LOG and SHARED marks. Then what only the larger screen has room for.
    NSArray<SDRChip*>* chips() const {
        NSMutableArray* out = [NSMutableArray array];
        auto add = [&](const std::string& t, SDRInk ink, bool filled = false) {
            SDRChip* c = [SDRChip new];
            c.text = str(t);
            c.ink = ink;
            c.filled = filled;
            [out addObject:c];
        };
        const Snapshot& s = u.snap_;
        if (u.set_.logging()) {
            const float t = u.log_.writing();
            add(t >= 0 ? "LOG " + clock_of(t) : "LOG", t >= 0 || u.set_.logs(u.set_.freq) || (u.dual() && u.set_.logs(u.set_.watch)) ? SDRInkRose : SDRInkDim, t >= 0);
        }
        if (u.fr_.share) add("SHARED", u.fr_.shown ? SDRInkMint : SDRInkDim, u.fr_.shown);
        if (s.rec_seconds >= 0) add("REC " + clock_of(s.rec_seconds), SDRInkRose, true);
        if (u.mute_) add("MUTE", SDRInkRose, true);
        if (u.scanner_) add(u.on_priority_ ? "PRIORITY" : "SCAN", u.on_air() ? SDRInkMint : SDRInkSky);
        if (u.follow_main_ > 0) add("FOLLOWING", SDRInkMint, true);
        if (u.unread_) add("J " + std::to_string(u.unread_), SDRInkMint);
        if (u.face() == Face::Fm && s.stereo) add("Stereo", SDRInkMint);
        if (s.deaf) add("REPLUG SDR", SDRInkRose, true);
        else if (s.comb) add("NOISY", SDRInkRose);
        if (!s.open) add("QUIET", SDRInkDim);
        if (s.clipping) add("STRONG", SDRInkRose);
        if (s.tag != Tag::None && s.open) add(tag_name(s.tag), s.tag == Tag::Voice ? SDRInkMint : s.tag == Tag::Music ? SDRInkSky : SDRInkDim);
        if (s.cleaning) add(s.whistles ? "CLEANED, " + std::to_string(s.whistles) + (s.whistles == 1 ? " WHISTLE" : " WHISTLES") : "CLEANED", SDRInkDim);
        if (s.watching) add(s.together ? "DUAL" : "SWAP", s.watch_open ? SDRInkMint : SDRInkDim);
        return out;
    }

    // Something of the original's is over the screen, and it has no drawing here.
    bool native_entry() const { return u.entry_ <= Entry::Pair || u.entry_ == Entry::LabelName || u.entry_ == Entry::ListName; }
    bool covered() const { return u.sheet_ || (u.entry_ != Entry::None && !native_entry()) || (u.view_ == View::Explore && u.deep_on()); }

    // draw_banner.
    SDRBanner* banner() const {
        if (!u.banner_until_ || u.book_.hits().empty() || u.view_ == View::Alerts || u.view_ == View::Welcome) return nil;
        const AlertBook::Hit& h = u.book_.hits().front();
        SDRBanner* b = [SDRBanner new];
        b.who = str(h.who);
        b.text = str(h.text);
        b.freqText = h.party.freq > 0 ? str(mhz(h.party.freq)) : @"";
        b.keys = u.banner_enter() ? @"Go there" : @"";
        return b;
    }

    NSArray<SDRMark*>* marks() const {
        NSMutableArray* out = [NSMutableArray array];
        for (const Detection& d : u.snap_.signals) {
            SDRMark* m = [SDRMark new];
            m.freq = d.freq;
            m.name = str(quick_label(d.freq, d.bandwidth));
            [out addObject:m];
        }
        for (const Bookmark& b : u.store_.bookmarks) {
            SDRMark* m = [SDRMark new];
            m.freq = b.freq;
            m.name = str(b.name);
            m.bookmark = YES;
            [out addObject:m];
        }
        return out;
    }

    void tune_near(double hz, double reach) {
        double best = 0, off = reach;
        auto look = [&](double f) {
            if (std::fabs(f - hz) < off) off = std::fabs(f - hz), best = f;
        };
        for (const Detection& d : u.snap_.signals) look(d.freq);
        for (const Bookmark& b : u.store_.bookmarks) look(b.freq);
        if (!best) {
            const Band& b = band_at(hz);
            const double grid = b.raster > 0 && b.raster < reach * 6 ? b.raster : std::clamp(u.set_.step, 1.0, std::max(1.0, reach));
            best = std::round(hz / grid) * grid;
        }
        u.tune(best, true);
    }

    // draw_dual and pane.
    double half_freq(int h) const { return h ? u.set_.watch : u.set_.freq; }
    Mode half_mode(int h) const { return h ? u.set_.watch_mode : u.set_.mode; }
    std::string pane_title(int h) const {
        const double f = half_freq(h);
        const Band& b = band_at(f);
        const KnownFreq* k = known_near(f, std::max(2e3, b.channel * 0.4));
        return fmt("%.4f MHz  ", f / 1e6) + mode_name(half_mode(h)) + "  " + (k ? k->name : b.name);
    }
    std::string pane_state(int h) const {
        const Snapshot& s = u.snap_;
        const bool open = u.set_.squelch > 0 ? (h ? s.watch_open : s.open) : (h ? s.watch_snr : s.snr) > 15;
        const bool live = s.together || (h ? s.on_watch : !s.on_watch);
        return open ? (live ? "talking" : "was talking") : live ? "" : "last look";
    }
    std::vector<float> pane_spectrum(int h) const {
        std::vector<float> v = h ? u.snap_.narrow_b : u.snap_.narrow;
        for (float& x : v) x -= u.snap_.floor;
        return v;
    }

    // draw_identify.
    SDRIdentity* identity() const {
        if (!u.identifying_) return nil;
        SDRIdentity* i = [SDRIdentity new];
        const Features& f = u.finding_.f;
        const Snapshot& s = u.snap_;
        i.facts = @[];
        i.title = i.sure = i.openness = i.why = i.about = i.footnote = i.mode = @"";
        if (!u.findings_) {
            i.listening = YES;
            i.title = @"Listening closely";
            i.about = @"Measuring width, modulation and rhythm.";
            return i;
        }
        if (f.kind == Kind::None || u.finding_.guesses.empty()) {
            const Band& b = band_at(u.set_.freq);
            i.nothing = YES;
            i.title = @"No clear signal here";
            i.why = b.wide ? @"Signals in this band are wider than the view, so they look like a raised floor." : @"It may come back: many signals are short. This keeps checking.";
            i.about = str(std::string(b.name) + ": " + b.note);
            return i;
        }
        const Guess& g = u.finding_.guesses[0];
        // What a decoder has read beats what the shape of the signal suggests.
        const FdmaDecoder::Live& n = s.fdma;
        const bool digital = s.brief.here || s.tetra.here || n.here;
        i.title = str(n.here ? n.nxdn ? "NXDN digital radio" : "dPMR digital radio" : g.name);
        i.sure = @(g.confidence >= 85 ? "Very likely" : g.confidence >= 60 ? "Likely" : g.confidence >= 40 ? "Possibly" : "Not sure");
        i.likely = g.confidence >= 60;
        i.openness = g.open == Openness::Plain ? @"" : str(openness_name(g.open));
        i.encrypted = g.open == Openness::Encrypted;
        i.why = str(n.here ? "Read by the decoder" : g.why);
        i.about = digital && !s.detail.empty() ? str(s.detail[0].title) : str(g.about + (s.tag != Tag::None ? std::string(" ") + tag_about(s.tag) : std::string()));
        i.mode = str(mode_name(g.mode));
        NSMutableArray* facts = [NSMutableArray array];
        if (const TetraDecoder::Live& r = s.tetra; r.here) {
            int open = 0, coded = 0;
            for (const TetraDecoder::Lane& a : r.lane)
                if (a.use == TetraDecoder::Use::Voice) ++(a.encrypted == 1 || a.end_to_end ? coded : open);
            [facts addObject:fact("Network", std::to_string(r.mcc) + "-" + std::to_string(r.mnc))];
            [facts addObject:fact("Area", r.area >= 0 ? std::to_string(r.area) : "not yet")];
            [facts addObject:fact("Calls now", std::to_string(open + coded))];
            [facts addObject:fact("Encrypted", std::to_string(coded))];
        } else if (n.here) {
            [facts addObject:fact(n.nxdn ? "RAN" : "Colour code", n.code >= 0 ? std::to_string(n.code) : "not yet")];
            [facts addObject:fact(n.group ? "Group" : "Called", n.to ? FdmaDecoder::address(n.nxdn, n.to) : "none")];
            [facts addObject:fact("Talking", n.from ? FdmaDecoder::address(n.nxdn, n.from) : "nobody")];
            [facts addObject:fact("Now", n.control ? "control" : n.encrypted ? "encrypted" : n.talking ? "speech" : n.data ? "data" : "quiet")];
        } else if (s.brief.here) {
            [facts addObject:fact("Colour code", s.brief.colour)];
            [facts addObject:fact("Talkgroup", s.brief.group)];
            [facts addObject:fact("Talking", s.brief.from)];
            [facts addObject:fact("Now", s.brief.now)];
        } else {
            const double unit = f.bandwidth > 20e3f ? 1000 : 100;
            [facts addObject:fact("Type", kind_name(f.kind))];
            [facts addObject:fact("Width", (f.kind == Kind::Wide && f.bandwidth > 1.5e6f ? "over " : "") + hertz(std::round(f.bandwidth / unit) * unit))];
            [facts addObject:fact("On air", fmt("%.0f%%", f.activity * 100))];
            if (f.symbol_rate > 0) [facts addObject:fact("Symbols", fmt("%.0f Bd", f.symbol_rate))];
            if (s.ctcss > 0 && u.set_.mode == Mode::NFM) [facts addObject:fact("Tone", fmt("%.1f Hz", s.ctcss))];
            if (s.dcs >= 0 && u.set_.mode == Mode::NFM) [facts addObject:fact("Squelch", fmt("D%03.0f", s.dcs))];
            if (f.pilot) [facts addObject:fact("Pilot", "19 kHz")];
            [facts addObject:fact("Strength", fmt("%.0f dB", f.snr))];
        }
        i.facts = facts;
        if (digital) i.footnote = @"Press I to learn what all of this means.";
        else if (g.open != Openness::Plain) i.footnote = str(g.listen[0] ? g.listen : openness_note(g.open));
        else if (u.finding_.guesses.size() > 1) i.footnote = str("Or: " + u.finding_.guesses[1].name);
        return i;
    }

    // draw_discover.
    const Band& sweep_band() const { return u.scan_band_ ? *u.scan_band_ : kEverything; }
    std::string sweep_state() const {
        const Snapshot& s = u.snap_;
        if (u.monitor_) return s.open && s.snr > 8 ? "on air now" : "watching " + std::to_string(u.hits_.size()) + " channels";
        const int passes = u.scan_pass_base_ + s.scan_pass;
        std::string t = passes ? "sweep " + std::to_string(passes + 1) + ", " + std::to_string(u.hits_.size()) + " found" + (s.deaf ? ", SDR is deaf" : s.comb ? ", noisy" : "") : "first sweep";
        if (!u.hits_.empty() && u.store_.scan.when && !s.scanning) {
            const long age = static_cast<long>(std::time(nullptr)) - u.store_.scan.when;
            if (age > 3600) t += age > 86400 ? ", from " + std::to_string(age / 86400) + " days ago" : ", from " + std::to_string(age / 3600) + " hours ago";
        }
        return t;
    }
    NSArray<SDRHit*>* hits() {
        NSMutableArray* out = [NSMutableArray array];
        const Snapshot& s = u.snap_;
        for (size_t i = 0; i < u.hits_.size(); ++i) {
            const ScanHit& h = u.hits_[i];
            SDRHit* o = [SDRHit new];
            o.ident = h.id;
            o.freq = h.freq;
            o.freqText = str(h.wide ? fmt("%.0f", h.freq / 1e6) : fmt("%.4f", h.freq / 1e6));
            const int bm = u.store_.find_bookmark(h.freq, 2e3);
            o.label = str(bm >= 0 ? u.store_.bookmarks[static_cast<size_t>(bm)].name : quick_label(h.freq, h.bandwidth));
            o.width = str(hertz(std::round(h.bandwidth / 1000) * 1000));
            o.tag = h.tag != Tag::None ? str(tag_name(h.tag)) : @"";
            o.isVoice = h.tag == Tag::Voice;
            o.isNew = u.is_new_.count(h.id) && u.is_new_[h.id];
            o.live = h.last_pass >= s.scan_pass - 1;
            o.sitting = u.monitor_ && i == u.monitor_at_;
            const int share = std::min(100, 100 * h.seen / std::max(1, s.scan_pass - h.first_pass + (s.scan_at >= h.freq ? 1 : 0)));
            o.share = s.scan_pass > 1 ? str(std::to_string(share) + "%") : @"";
            o.snr = h.snr;
            [out addObject:o];
        }
        return out;
    }

    // draw_bands and draw_about.
    static SDRBand* band(int row) {
        const Band& b = row ? bands()[static_cast<size_t>(row - 1)] : kEverything;
        SDRBand* o = [SDRBand new];
        o.row = row;
        o.lo = b.lo;
        o.hi = b.hi;
        o.name = str(b.name);
        o.group = str(b.group);
        o.range = str(fmt("%.5g", b.lo / 1e6) + " to " + fmt("%.5g MHz", b.hi / 1e6));
        o.note = str(b.note);
        o.teach = row && b.teach ? str(b.teach) : @"";
        o.mode = str(mode_name(b.mode));
        o.channels = str(b.raster > 0 ? hertz(b.raster) + " apart" : "no fixed grid");
        o.width = str(hertz(b.channel));
        o.span = str(hertz(b.hi - b.lo));
        o.pairs = b.duplex != 0 ? str("Radios transmit " + hertz(std::fabs(b.duplex)) + (b.duplex < 0 ? " below" : " above") + " what you hear. Press U twice to listen to both.") : @"";
        std::string worth;
        int known = 0;
        for (const KnownFreq& x : known_freqs())
            if (row && x.freq >= b.lo && x.freq <= b.hi && ++known <= 8) worth += (worth.empty() ? "" : ", ") + mhz(x.freq) + " " + x.name;
        o.worth = str(worth);
        o.reachable = b.hi > Source::kMin && b.lo < Source::kMax;
        return o;
    }

    // draw_saved: the lists to choose from, and the one open.
    NSArray<SDRTab*>* saved_tabs() const {
        NSMutableArray* out = [NSMutableArray array];
        for (const Ui::SavedTabAt& t : u.saved_tabs()) {
            SDRTab* o = [SDRTab new];
            o.name = str(t.name);
            o.count = t.count;
            o.rgb = t.kind == Ui::SavedTab::Label ? label_ink(t.name) : kAmber;
            [out addObject:o];
        }
        return out;
    }
    void pick_saved_tab(int at) {
        // As the arrows do it on the original, so the history is put together the same way.
        const int n = static_cast<int>(u.saved_tabs().size());
        for (int i = 0; i < n && u.saved_tab() != at; ++i) key(Key::Right);
    }
    bool history() const { return u.saved_tab_ == Ui::SavedTab::History; }
    NSArray<SDRSaved*>* saved() const {
        NSMutableArray* out = [NSMutableArray array];
        const bool history = this->history();
        const std::vector<size_t> rows = history ? std::vector<size_t>{} : u.saved_rows();
        const size_t n = history ? u.recent_.size() : rows.size();
        for (size_t i = 0; i < n; ++i) {
            SDRSaved* o = [SDRSaved new];
            o.row = static_cast<NSInteger>(i);
            o.labels = @"";
            if (history) {
                const LogEntry& e = u.recent_[i];
                o.freq = e.freq;
                o.name = str(quick_label(e.freq, e.bandwidth));
                o.detail = str(clock_text(e.last, "today %H:%M", "%d %b %H:%M") + ", heard " + std::to_string(e.count) + (e.count == 1 ? " time" : " times"));
            } else {
                const Bookmark& b = u.store_.bookmarks[rows[i]];
                o.freq = b.freq;
                o.name = str(b.name);
                o.detail = str(b.pair > 0 ? "+" + mhz(b.pair) + " " + mode_name(b.mode) : std::string(mode_name(b.mode)));
                o.priority = std::fabs(u.store_.scan_list.priority - b.freq) < 1;
                o.skipped = u.store_.skipped(b.freq);
                o.alert = b.bell;
                o.sitting = u.scanner_ && std::fabs(u.visit_freq_ - b.freq) < 1;
                o.talking = u.snap_.open && u.snap_.snr > 8;
                // Its labels, except the one whose list this is.
                std::string more;
                for (const std::string& l : b.labels) {
                    if (u.saved_tab_ == Ui::SavedTab::Label && l == u.saved_label_) continue;
                    if (more.empty()) o.labelRgb = label_ink(l);
                    more += (more.empty() ? "" : ", ") + l;
                }
                o.labels = str(more);
            }
            o.freqText = str(fmt("%.4f", o.freq / 1e6));
            [out addObject:o];
        }
        return out;
    }
    std::string saved_empty() const {
        return history() ? "Signals found with Discover and Seek are remembered here."
                         : "Press K while listening, or on a signal in Discover, to save it. Then T here gives it a label, such as Air or Work, and each label gets a list of its own. Tab, then D finds and labels signals by itself.";
    }

    // draw_busy.
    SDRBusy* busy() const {
        if (!u.busy_card_) return nil;
        const Activity* a = u.store_.activity_at(u.busy_freq_);
        SDRBusy* o = [SDRBusy new];
        o.freqText = str(mhz(u.busy_freq_) + " MHz");
        o.name = str(u.busy_name_);
        const std::time_t t = std::time(nullptr);
        o.hour = std::localtime(&t)->tm_hour;
        NSMutableArray *looks = [NSMutableArray array], *share = [NSMutableArray array];
        int best = -1, total = 0, known = 0;
        float best_share = 0;
        for (int h = 0; h < 24; ++h) {
            const int n = a ? a->looks[h] : 0;
            const float s = n ? static_cast<float>(a->busy[h]) / static_cast<float>(n) : 0;
            total += n;
            if (n >= 2) {
                ++known;
                if (s > best_share) best_share = s, best = h;
            }
            [looks addObject:@(n)];
            [share addObject:@(s)];
        }
        o.looks = looks;
        o.share = share;
        if (!total) o.summary = @"Not looked at yet. Discover's sweeps and watch, the bookmark scan and listening fill this in as they go.";
        else if (best < 0 || best_share < 0.02f) o.summary = str("Quiet at every hour looked at so far, from " + std::to_string(total) + " looks.");
        else o.summary = str("Busiest around " + fmt("%02.0f:00", best) + ", on the air " + fmt("%.0f%%", best_share * 100) + " of the time then. " + std::to_string(total) + " looks so far" + (known < 24 ? "; hours without a column are not yet seen." : "."));
        return o;
    }

    // draw_log: one frequency, or every one; and which of its lists.
    bool log_here() const { return u.log_show_ == Ui::LogShow::Here; }
    int log_list() const {
        if (u.log_show_ == Ui::LogShow::Groups) return 2;
        return (log_here() ? u.log_tab_ == 1 : u.log_show_ == Ui::LogShow::Messages) ? 1 : 0;
    }
    bool log_on() const { return log_here() ? u.set_.logs(u.log_freq_) : u.set_.logging(); }
    std::string log_state() const {
        if (const float t = u.log_.writing(); t >= 0) return "LOG " + clock_of(t);
        if (u.deep_on() && u.deep_save_ != Ui::DeepKeep::Nothing) return "LOG: deep scan";
        return log_on() ? log_here() || u.set_.log_all ? "LOG is on" : "LOG is on for " + std::to_string(u.set_.log_on.size()) : "Log is off";
    }
    NSArray<NSString*>* log_tabs() const {
        if (log_here()) return @[ str("Recordings " + std::to_string(u.clip_rows().size())), str("Messages " + std::to_string(u.message_rows().size())) ];
        return @[ @"By frequency", @"Recordings", @"Messages" ];
    }
    int log_tab() const { return log_here() ? u.log_tab_ : static_cast<int>(u.log_show_) - 1; }
    void pick_log_tab(int at) {
        for (int i = 0; i < 3 && log_tab() != at; ++i) key(Key::Right);
    }

    // draw_clips.
    NSArray<SDRClip*>* clips() const {
        NSMutableArray* out = [NSMutableArray array];
        const bool with_freq = !log_here();
        const std::vector<int> rows = u.clip_rows();
        for (size_t r = 0; r < rows.size(); ++r) {
            const Clip& x = u.clips_[static_cast<size_t>(rows[r])];
            SDRClip* o = [SDRClip new];
            o.row = static_cast<NSInteger>(r);
            o.ident = x.id;
            o.when = str(clock_text(x.when, "%H:%M:%S", "%d %b %H:%M"));
            o.freqText = str(mhz(x.freq));
            const size_t space = x.who.find(' ');
            const std::string who = x.who.empty() ? with_freq ? u.place_name(x.freq) : x.mode == Mode::AM ? "Airband voice" : "Voice" : x.who.rfind("radio ", 0) == 0 ? x.who.substr(6) : x.who.substr(0, space);
            std::string sub = x.who.empty() ? "" : x.who.rfind("radio ", 0) == 0 || space == std::string::npos ? "" : x.who.substr(space + 1) + " ";
            if (!x.to.empty()) sub += "to " + x.to;
            if (x.who.empty()) sub = x.tone > 0 ? fmt("Tone %.1f Hz", static_cast<double>(x.tone)) : x.dcs >= 0 ? fmt("Squelch code D%03.0f", x.dcs) : fmt("%.0f dB", static_cast<double>(x.snr));
            o.who = str(who);
            o.extra = str(sub);
            const bool on = u.clip_playing_ == x.id;
            o.length = str(clock_of((on ? u.snap_.play_at : x.seconds) + 0.5f));
            std::vector<float> shape;
            for (char d : x.shape) shape.push_back(static_cast<float>(d <= '9' ? d - '0' : d - 'a' + 10) / 15);
            o.shape = floats(shape);
            o.heard = x.heard;
            o.playing = on;
            [out addObject:o];
        }
        return out;
    }
    std::string clips_size() const {
        double mb = 0;
        for (int i : u.clip_rows()) mb += static_cast<double>(u.clips_[static_cast<size_t>(i)].seconds) * ClipLog::kRate * 2 / 1e6;
        return fmt("%.1f MB", mb);
    }

    // draw_notes and draw_reading.
    NSArray<SDRMessage*>* messages() const {
        NSMutableArray* out = [NSMutableArray array];
        const auto& all = u.messages_.all();
        const std::vector<int> rows = u.message_rows();
        for (size_t r = 0; r < rows.size(); ++r) {
            const MessageLog::Entry& e = all[static_cast<size_t>(rows[r])];
            const Message& m = e.m;
            SDRMessage* o = [SDRMessage new];
            o.row = static_cast<NSInteger>(r);
            o.from = str(sender(m));
            o.kind = str(m.kind);
            o.text = str(m.text);
            o.when = str(clock_text(m.time, "%H:%M:%S", "%d %b %H:%M"));
            o.freqText = str(mhz(m.freq));
            o.saved = e.saved;
            o.state = e.saved ? @"saved" : @"gone when you close";
            if (m.picture) {
                const Picture& p = *m.picture;
                o.hasPicture = YES;
                o.aspect = p.aspect;
                o.progress = static_cast<float>(p.rows) / static_cast<float>(std::max(1, p.height));
                o.text = str(p.done ? "A picture" : "Coming in: " + std::to_string(100 * p.rows / std::max(1, p.height)) + "%");
                o.state = str(!p.done ? "coming in " + std::to_string(100 * p.rows / std::max(1, p.height)) + "%" : p.saved ? "saved" : "not saved");
            }
            [out addObject:o];
        }
        return out;
    }
    const Picture* picture(NSInteger row) const {
        const std::vector<int> rows = u.message_rows();
        if (row < 0 || row >= static_cast<NSInteger>(rows.size())) return nullptr;
        return u.messages_.all()[static_cast<size_t>(rows[static_cast<size_t>(row)])].m.picture.get();
    }

    // draw_groups.
    NSArray<SDRGroup*>* groups() const {
        NSMutableArray* out = [NSMutableArray array];
        const auto& g = u.groups();
        for (size_t i = 0; i < g.size(); ++i) {
            const Ui::Group& x = g[i];
            SDRGroup* o = [SDRGroup new];
            o.row = static_cast<NSInteger>(i);
            o.freq = x.freq;
            o.freqText = str(fmt("%.3f", x.freq / 1e6));
            o.name = str(u.place_name(x.freq));
            o.counts = str(std::to_string(x.clips) + " recorded, " + std::to_string(x.messages) + (x.messages == 1 ? " message" : " messages"));
            o.kind = str(x.kind);
            o.ink = ink_of(x.ink);
            NSMutableArray* hours = [NSMutableArray array];
            for (int h : x.hours) [hours addObject:@(h)];
            o.hours = hours;
            [out addObject:o];
        }
        return out;
    }

    // draw_options, in its order. Rows are known by the number option() knows them by.
    NSArray<SDROption*>* options() const {
        NSMutableArray* out = [NSMutableArray array];
        for (int at = 0; at < kOptions; ++at) {
            const int i = kOptionRows[at];
            SDROption* o = [SDROption new];
            o.row = i;
            o.name = str(kOptionNames[i]);
            o.note = str(kOptionNotes[i]);
            // These two are about the Cardputer's screen. On a Mac they mean the display and its sleep.
            if (i == 18) o.note = @"While the radio runs the Mac stays awake. Stays on: the display too. Otherwise the display sleeps as set in System Settings.";
            if (i == 19) o.note = @"When the display sleeps or the Mac is locked. Stops: the radio rests too, unless it is recording, keeping a log or scanning.";
            o.isAction = action_row(i);
            o.value = str(o.isAction ? (i == 11 && u.snap_.calibrating ? "Measuring" : i == 16 ? u.option_value(i) : "") : u.option_value(i));
            [out addObject:o];
        }
        return out;
    }
    void change(int row, int dir) {
        for (int at = 0; at < kOptions; ++at)
            if (kOptionRows[at] == row) u.option_row_ = at;
        u.option(row, dir);
    }

    // draw_sky.
    std::string sky_status(SDRInk& ink) const {
        const Meteor::Status st = u.eng_.meteor().status();
        if (st.frames) return ink = SDRInkMint, "Receiving Meteor-M: " + std::to_string(st.lines) + " lines" + (st.time.empty() ? "" : ", " + st.time.substr(0, 8) + " on board");
        if (u.sky_good_) return ink = SDRInkAmber, "Signal lost, waiting for it to come back (" + std::to_string(st.lines) + " lines)";
        if (u.snap_.snr > 4) return ink = SDRInkAmber, "Something on the air here, " + fmt("%.0f dB", u.snap_.snr) + ". Checking it.";
        return ink = SDRInkDim, "Waiting for a satellite";
    }
    std::string sky_title() const {
        const SkyTry& now = kSkyTries[u.sky_try_];
        return mhz(now.freq) + " MHz, " + (now.fast ? "80k" : "72k");
    }

    // draw_entry and draw_label_name.
    std::string entry_title() const {
        switch (u.entry_) {
            case Entry::Frequency: return "Go to a frequency";
            case Entry::Name: return "Name this bookmark";
            case Entry::Pair: return "Save which?";
            case Entry::LabelName: return u.label_old_.empty() ? "New label" : "Another name for " + u.label_old_;
            case Entry::ListName: return "Name of the scan list";
            default: return "";
        }
    }
    std::string entry_note() const {
        switch (u.entry_) {
            case Entry::Frequency: return "Go to frequency, " + fmt("%.4g", Source::kMin / 1e6) + " to " + fmt("%.4g MHz", Source::kMax / 1e6);
            case Entry::Name: return u.naming_ >= 0 && u.naming_ < static_cast<int>(u.store_.bookmarks.size()) ? mhz(u.store_.bookmarks[static_cast<size_t>(u.naming_)].freq) + " MHz" : "";
            case Entry::Pair: return mhz(u.set_.freq) + " and " + mhz(u.set_.watch) + " MHz";
            default: return "";
        }
    }
    // What the empty field is for, or how to type into it.
    std::string entry_hint() const {
        switch (u.entry_) {
            case Entry::Frequency: return "B or Space types the dot";
            case Entry::LabelName: return "Work, Air, Neighbours...";
            case Entry::ListName: return "Evening round";
            default: return "";
        }
    }
    std::string entry_text() const { return u.text_; }

    // draw_explore, as the original draws it: the listening screen for what is heard.
    NSData* listening(Canvas& c) const {
        c.unclip();
        c.clear(kInk);
        u.draw_explore(c);
        return rgba(c);
    }
};

@implementation SDRRadio {
    std::unique_ptr<Store> _store;
    std::unique_ptr<ClipLog> _clips;
    std::unique_ptr<DisplayTap> _tap;
    std::unique_ptr<Engine> _engine;
    std::unique_ptr<Ui> _ui;
    std::unique_ptr<MacUi> _mac;
    std::unique_ptr<Canvas> _canvas;
    std::atomic<std::FILE*> _log;
    long _saved_at;
}

- (instancetype)initWithFolder:(NSString*)folder simulated:(BOOL)simulated sound:(BOOL)sound callsigns:(NSString*)callsigns {
    if (!(self = [super init])) return nil;
    _folder = [folder copy];
    signal(SIGPIPE, SIG_IGN);
    AudioOut::native = play_with_core_audio;
    _store = std::make_unique<Store>(folder.fileSystemRepresentation);
    _store->load();
    dmr_memory::load(_store->dir() + "/dmr.tsv");
    // A list the person put in the folder comes first, then the one built into the app.
    radio_ids::load_async(_store->dir());
    const std::string own = callsigns ? callsigns.fileSystemRepresentation : "", dir = _store->dir();
    std::thread([own, dir] {
        for (const char* name : {"/DMRIds.dat", "/user.csv", "/dmrids.txt"})
            if (std::ifstream(dir + name)) return;
        std::ifstream in(own, std::ios::binary);
        std::stringstream all;
        if (!own.empty() && in && all << in.rdbuf()) radio_ids::load_text(all.str());
    }).detach();

    // What happened last time, for when something goes wrong.
    _log = std::fopen((_store->dir() + "/app.log").c_str(), "w");
    _clips = std::make_unique<ClipLog>(_store->dir() + "/clips");
    _tap = std::make_unique<DisplayTap>();
    std::atomic<std::FILE*>* log = &_log;
    auto last = std::make_shared<std::string>();
    _engine = std::make_unique<Engine>(
        [=](std::string& error) {
            const char* ppm = std::getenv("SDR_SIM_PPM");
            auto s = simulated ? make_sim_source(true, ppm ? static_cast<float>(std::atof(ppm)) : 0.f) : open_rtlsdr_source(error);
            const std::string now = s ? "receiver: " + s->name() : error;
            if (now != *last && *log) {
                *last = now;
                std::fprintf(*log, "%s %s\n", clock_text(std::time(nullptr), "%H:%M:%S", "%H:%M:%S").c_str(), now.c_str());
                std::fflush(*log);
            }
            return s;
        },
        sound);
    _engine->log_to(_clips.get());
    _engine->tap_to(_tap.get());
    _ui = std::make_unique<Ui>(*_engine, *_store, *_clips);
    // The original finds the map beside the program, which on a Mac is in the app's Resources.
    if (NSString* res = NSBundle.mainBundle.resourcePath) {
        const std::string dir = std::string(res.fileSystemRepresentation) + "/map";
        _ui->map_.open(dir + "/map.bin");
        if (DIR* d = opendir(dir.c_str())) {
            while (const dirent* e = readdir(d))
                if (std::strncmp(e->d_name, "streets_", 8) == 0) _ui->streets_.open(dir + "/" + e->d_name);
            closedir(d);
        }
    }
    _ui->launcher(true, false);  // the sound can go on with the display asleep; the display can't be dimmed from here
    _mac = std::make_unique<MacUi>(*_ui);
    _canvas = std::make_unique<Canvas>();
    _saved_at = millis();
    return self;
}

- (BOOL)tick {
    if (!_ui) return NO;
    if (millis() - _saved_at > 30000) _saved_at = millis(), dmr_memory::save();
    return _ui->update();
}

- (void)finish {
    if (!_ui) return;
    _ui->finish();
    _engine->tap_to(nullptr);
    _mac.reset();
    _ui.reset();
    _engine.reset();  // it feeds the rest, so it goes first
    _tap.reset();
    _clips.reset();
    dmr_memory::save();
    if (std::FILE* f = _log.exchange(nullptr)) std::fclose(f);
}

- (BOOL)wantsToQuit { return _ui->quit(); }
- (BOOL)keepAwake { return _mac->u.snap_.connected && !_ui->resting(); }
- (BOOL)keepScreenOn { return self.keepAwake && _ui->screen().bright; }
- (void)behind:(BOOL)on { _ui->behind(on); }

// ---- keys

static Key key_of(SDRKey k) {
    static const Key keys[] = {Key::None, Key::Up, Key::Down, Key::Left, Key::Right, Key::Enter, Key::Esc, Key::Backspace, Key::Tab, Key::Char};
    return keys[k];
}
- (void)press:(SDRKey)key character:(unichar)ch repeated:(BOOL)repeated held:(NSInteger)ms {
    KeyPress k{key_of(key), ch < 127 ? static_cast<char>(ch) : '\0'};
    k.repeat = repeated;
    k.held = ms;
    _ui->key(k);
}
- (void)releaseKey:(SDRKey)key held:(NSInteger)ms {
    KeyPress k{key_of(key), 0};
    k.release = true;
    k.held = ms;
    _ui->key(k);
}
- (void)type:(NSString*)ch {
    if (ch.length) [self press:SDRKeyChar character:[ch characterAtIndex:0] repeated:NO held:0];
}
- (float)quitHold { return _mac->u.quit_hold_; }

// ---- where we are

- (NSInteger)rawView { return static_cast<NSInteger>(_mac->u.view_); }
- (SDRView)view { return static_cast<SDRView>(std::min<NSInteger>(self.rawView, SDRViewUnknown)); }
- (void)setView:(SDRView)v { _mac->show(static_cast<MacUi::View>(v)); }
- (SDREntry)entry { return static_cast<SDREntry>(_mac->u.entry_); }
- (NSString*)entryTitle { return str(_mac->entry_title()); }
- (NSString*)entryText { return str(_mac->entry_text()); }
- (NSString*)entryNote { return str(_mac->entry_note()); }
- (NSString*)entryHint { return str(_mac->entry_hint()); }
- (NSString*)toast { return _mac->u.toast_until_ ? str(_mac->u.toast_) : nil; }
- (BOOL)covered { return _mac->covered(); }
- (SDRBanner*)banner { return _mac->banner(); }
- (void)closeBanner { _mac->u.banner_until_ = 0, _mac->u.dirty_ = true; }
- (NSString*)place { return str(_mac->u.store_.here().name); }
- (BOOL)logging { return _mac->u.set_.logging(); }
- (BOOL)deepRunning { return _mac->u.deep_.running(); }
- (float)deepProgress { return static_cast<float>(_mac->u.deep_.progress(millis())); }
- (BOOL)connected { return _mac->u.snap_.connected; }
- (BOOL)calibrating { return _mac->u.snap_.calibrating; }
- (BOOL)seeking { return _mac->u.snap_.seeking; }
- (BOOL)scanning { return _mac->u.snap_.scanning; }
- (NSString*)status { return str(_mac->u.snap_.status); }
- (NSString*)device { return str(_mac->u.snap_.device); }
- (NSInteger)unheard { return _mac->u.clips_new_; }
- (NSInteger)lost { return static_cast<NSInteger>(_mac->u.snap_.lost); }
- (NSInteger)callsigns { return static_cast<NSInteger>(radio_ids::size()); }
- (BOOL)useCallsigns:(NSString*)file {
    std::ifstream in(file.fileSystemRepresentation, std::ios::binary);
    std::stringstream all;
    if (!in || !(all << in.rdbuf())) return NO;
    const std::string text = all.str();
    if (text.size() < 1000000 || text.compare(0, 8, "RADIO_ID")) return NO;  // an error page, or half a file
    NSString* to = [_folder stringByAppendingPathComponent:@"user.csv"];
    std::ofstream out(to.fileSystemRepresentation, std::ios::binary);
    if (!out.write(text.data(), static_cast<std::streamsize>(text.size()))) return NO;
    radio_ids::load_text(text);
    return YES;
}
- (double)reachLow { return Source::kMin; }
- (double)reachHigh { return Source::kMax; }
- (double)seekingAt { return _mac->u.snap_.scan_at; }
- (NSData*)smallScreen {
    _ui->draw(*_canvas);
    return rgba(*_canvas);
}

// ---- listening

- (double)freq { return _mac->u.set_.freq; }
- (double)step { return _mac->u.set_.step; }
- (NSString*)station { return str(_mac->u.station_label()); }
- (NSString*)info { return str(_mac->info()); }
- (NSString*)stepText { return str(hertz(self.step)); }
- (NSString*)widthText { return str(hertz(mode_bandwidth(_mac->u.set_.mode, _mac->u.set_.width))); }
- (NSString*)bandNote { return str(std::string(band_at(self.freq).name) + ". " + band_at(self.freq).note); }
- (NSInteger)mode { return static_cast<NSInteger>(_mac->u.focused_mode()); }
- (void)setMode:(NSInteger)m { _mac->u.set_mode(static_cast<Mode>(m)); }
- (NSInteger)width { return _mac->u.set_.width; }
- (void)setWidth:(NSInteger)v { _mac->u.set_.width = static_cast<int>(v), _mac->u.apply(); }
- (NSInteger)squelch { return _mac->u.set_.squelch; }
- (void)setSquelch:(NSInteger)v { _mac->u.set_.squelch = static_cast<int>(v), _mac->u.apply(); }
- (NSInteger)volume { return _mac->u.set_.volume; }
- (void)setVolume:(NSInteger)v { _mac->u.set_.volume = static_cast<int>(std::clamp<NSInteger>(v, 0, 10)), _mac->u.mute_ = false, _mac->u.apply(); }
- (NSInteger)cleaner { return _mac->u.set_.clean; }
- (void)setCleaner:(NSInteger)v { _mac->u.set_.clean = static_cast<int>(v), _mac->u.apply(); }
- (NSInteger)palette { return _mac->u.set_.palette; }
- (void)setPalette:(NSInteger)v { _mac->u.set_.palette = static_cast<int>(v), _mac->u.apply(); }
- (NSArray<NSString*>*)modes {
    NSMutableArray* a = [NSMutableArray array];
    for (int i = 0; i < static_cast<int>(Mode::Count); ++i) [a addObject:str(mode_name(static_cast<Mode>(i)))];
    return a;
}
- (NSArray<NSString*>*)widths { return list(kWidthNames, 3); }
- (NSArray<NSString*>*)squelches { return list(kSquelchNames, kSquelchSteps); }
- (NSArray<NSString*>*)cleaners { return list(kCleanNames, Cleaner::kLevels); }
- (NSArray<NSString*>*)palettes {
    NSMutableArray* a = [NSMutableArray array];
    for (const Palette& p : kPalettes) [a addObject:str(p.name)];
    return a;
}
- (NSArray<NSString*>*)steps {
    NSMutableArray* a = [NSMutableArray array];
    for (double s : kSteps) [a addObject:str(hertz(s))];
    return a;
}
- (NSInteger)stepIndex {
    int i = 0;
    while (i < kStepCount - 1 && kSteps[i] < self.step - 0.5) ++i;
    return i;
}
- (void)setStepIndex:(NSInteger)i { _mac->u.set_.step = kSteps[std::clamp<NSInteger>(i, 0, kStepCount - 1)], _mac->u.apply(); }
- (BOOL)muted { return _mac->u.mute_; }
- (void)setMuted:(BOOL)on { _mac->u.mute_ = on, _mac->u.apply(); }
- (BOOL)peaks { return _mac->u.set_.peaks; }
- (void)setPeaks:(BOOL)on { _mac->u.set_.peaks = on, _tap->reset_peaks(), _mac->u.apply(); }
- (BOOL)recording { return !_mac->u.rec_path_.empty(); }
- (BOOL)open { return _mac->u.snap_.open; }
- (float)snr { return std::max(0.f, _mac->u.snap_.snr); }
- (NSArray<SDRChip*>*)chips { return _mac->chips(); }
- (SDRChip*)kind { return _mac->kind(); }
- (BOOL)waterfallOnly { return _mac->u.set_.waterfall; }
- (NSData*)listening { return _mac->listening(*_canvas); }
- (void)toggleWaterfall {
    if (self.view != SDRViewExplore) self.view = SDRViewExplore;
    _mac->key('y');
}
- (NSArray<SDRMark*>*)marks { return _mac->marks(); }
- (double)passLow {
    const Settings& s = _mac->u.set_;
    const double bw = mode_bandwidth(s.mode, s.width);
    return s.freq + (s.mode == Mode::USB ? 300 : s.mode == Mode::LSB ? -bw - 300 : -bw / 2);
}
- (double)passHigh { return self.passLow + mode_bandwidth(_mac->u.set_.mode, _mac->u.set_.width); }
- (double)span { return kSpans[_mac->u.set_.zoom]; }
- (void)tune:(double)hz { _mac->u.tune(hz, true); }
- (void)tuneNear:(double)hz reach:(double)reach { _mac->tune_near(hz, reach); }
- (void)stepBy:(NSInteger)d { _mac->u.step_by(static_cast<int>(d)); }
- (void)seek:(NSInteger)d {
    if (self.view != SDRViewExplore) self.view = SDRViewExplore;
    _mac->key(d > 0 ? Key::Up : Key::Down);
}
- (void)record { _mac->u.toggle_record(); }
- (void)bookmark {
    if (_mac->u.view_ != MacUi::View::Explore) self.view = SDRViewExplore;
    _mac->key('k');
}

// ---- the picture

+ (float)nothing { return DisplayTap::kNothing; }
- (BOOL)traceFrom:(double)lo to:(double)hi count:(NSInteger)n level:(float*)level peaks:(float*)peaks { return _tap && _tap->trace(lo, hi, static_cast<int>(n), level, peaks); }
- (double)windowCentre { return _mac->u.snap_.centre; }
- (double)windowWidth { return Source::kRate; }
- (const uint8_t*)waterfall { return _tap->rows(); }
- (NSInteger)waterfallBins { return DisplayTap::kBins; }
- (NSInteger)waterfallRows { return DisplayTap::kRows; }
- (const double*)waterfallCentres { return _tap->centres(); }
- (uint64_t)waterfallWritten { return _tap ? _tap->written() : 0; }
- (NSData*)paletteStops {
    std::vector<float> v;
    for (Rgb c : kPalettes[_mac->u.set_.palette].stops)
        for (int s = 16; s >= 0; s -= 8) v.push_back(static_cast<float>(c >> s & 255) / 255);
    return floats(v);
}

// ---- dual watch

- (BOOL)dual { return _mac->u.dual(); }
- (double)dualFreq { return _mac->u.set_.watch; }
- (NSInteger)focus { return _mac->u.watch_focus_; }
- (NSString*)dualState {
    const Snapshot& s = _mac->u.snap_;
    return s.hushed || s.watch_hushed ? @"Digital left out" : s.together ? @"Both at once" : @"Taking turns";
}
- (void)toggleDual {
    if (self.view != SDRViewExplore) self.view = SDRViewExplore;
    _mac->u.dual_toggle();
    _mac->u.apply();
}
- (void)focusOn:(NSInteger)half { _mac->u.watch_focus_ = half ? 1 : 0, _mac->u.apply(); }
- (void)nextPair { _mac->u.next_pair(); }
- (NSString*)paneTitle:(NSInteger)h { return str(_mac->pane_title(static_cast<int>(h))); }
- (NSString*)paneState:(NSInteger)h { return str(_mac->pane_state(static_cast<int>(h))); }
- (NSData*)paneSpectrum:(NSInteger)h { return floats(_mac->pane_spectrum(static_cast<int>(h))); }
- (double)paneWidth:(NSInteger)h { return mode_bandwidth(_mac->half_mode(static_cast<int>(h)), h ? 1 : _mac->u.set_.width); }

// ---- identify

- (SDRIdentity*)identity { return _mac->identity(); }
- (NSArray<SDRFact*>*)channelFacts {
    NSMutableArray* a = [NSMutableArray array];
    for (const auto& f : _mac->u.snap_.detail) [a addObject:fact(f.title, f.text)];
    return a;
}
- (void)identify {
    if (_mac->u.identifying_) return;
    if (self.view != SDRViewExplore) self.view = SDRViewExplore;
    _mac->key(Key::Enter);
}
- (void)closeIdentify { _mac->u.stop_identify(), _mac->u.dirty_ = true; }
- (void)acceptIdentity {
    if (_mac->u.identifying_) _mac->key(Key::Enter);
}

// ---- discover

- (NSString*)sweepTitle { return str(_mac->sweep_band().name); }
- (NSString*)sweepState { return str(_mac->sweep_state()); }
- (NSString*)sweepNote { return str(_mac->sweep_band().note); }
- (NSString*)sweepEmpty {
    const Snapshot& s = _mac->u.snap_;
    if (!s.scan_pass) return @"Sweeping";
    return s.deaf ? @"The SDR stopped hearing. Unplug it for 10 s." : s.comb ? @"Only interference so far. Try moving the antenna." : @"Nothing yet. Still listening.";
}
- (NSString*)sortName { return str(kSortNames[static_cast<int>(_mac->u.sort_)]); }
- (double)sweepLow { return _mac->u.snap_.scan_lo; }
- (double)sweepHigh { return _mac->u.snap_.scan_hi; }
- (double)sweepAt { return _mac->u.snap_.scan_at; }
- (NSData*)panorama { return floats(_mac->u.pano_); }
- (NSData*)panoramaPeak { return floats(_mac->u.pano_peak_); }
- (NSArray<SDRHit*>*)hits { return _mac->hits(); }
- (BOOL)watchingHits { return _mac->u.monitor_; }
- (NSInteger)pickedHit { return _mac->u.hit_id_; }
- (void)setPickedHit:(NSInteger)i { _mac->u.hit_id_ = static_cast<int>(i), _mac->u.moved_ = true, _mac->u.dirty_ = true; }
- (void)sweepBand:(NSInteger)row {
    _mac->u.monitor_ = false;
    _mac->u.start_discover(row ? &bands()[static_cast<size_t>(row - 1)] : nullptr, false);
}
- (NSInteger)sweepRow { return _mac->u.scan_band_ ? _mac->u.scan_band_ - bands().data() + 1 : 0; }

// ---- bands

- (NSArray<SDRBand*>*)bands {
    NSMutableArray* a = [NSMutableArray array];
    for (int i = 0; i <= static_cast<int>(bands().size()); ++i) [a addObject:MacUi::band(i)];
    return a;
}
- (NSInteger)pickedBand { return _mac->u.view_ == MacUi::View::About && _mac->u.about_ ? _mac->u.about_ - bands().data() + 1 : _mac->u.band_row_; }
- (void)setPickedBand:(NSInteger)row {
    if (_mac->u.view_ == MacUi::View::About) _mac->u.go(MacUi::View::Bands);  // the page beside the list says it all
    _mac->u.band_row_ = static_cast<int>(row);
    _mac->u.dirty_ = true;
}

// ---- bookmarks, by label, and history

- (NSArray<SDRTab*>*)savedTabs { return _mac->saved_tabs(); }
- (NSInteger)savedTab { return _mac->u.saved_tab(); }
- (void)setSavedTab:(NSInteger)i { _mac->pick_saved_tab(static_cast<int>(i)); }
- (BOOL)history { return _mac->history(); }
- (NSArray<SDRSaved*>*)saved { return _mac->saved(); }
- (NSInteger)pickedSaved { return _mac->u.saved_row_; }
- (void)setPickedSaved:(NSInteger)row { _mac->u.saved_row_ = static_cast<int>(row), _mac->u.dirty_ = true; }
- (NSString*)savedEmpty { return str(_mac->saved_empty()); }
- (BOOL)scanningBookmarks { return _mac->u.scanner_; }
- (BOOL)labelOpen { return _mac->u.saved_tab_ == Ui::SavedTab::Label; }
- (SDRBusy*)busy { return _mac->busy(); }
- (void)closeBusy { _mac->u.busy_card_ = false, _mac->u.dirty_ = true; }

// ---- the log

- (BOOL)logHere { return _mac->log_here(); }
- (NSString*)logFreqText { return str(mhz(_mac->u.log_freq_)); }
- (NSString*)logState { return str(_mac->log_state()); }
- (BOOL)logOn { return _mac->log_on(); }
- (BOOL)logWriting { return _mac->u.log_.writing() >= 0; }
- (NSArray<NSString*>*)logTabs { return _mac->log_tabs(); }
- (NSInteger)logTab { return _mac->log_tab(); }
- (void)setLogTab:(NSInteger)i { _mac->pick_log_tab(static_cast<int>(i)); }
- (NSInteger)logList { return _mac->log_list(); }
- (NSArray<SDRClip*>*)clips { return _mac->clips(); }
- (NSArray<SDRMessage*>*)messages { return _mac->messages(); }
- (NSArray<SDRGroup*>*)groups { return _mac->groups(); }
- (NSString*)clipsSize { return str(_mac->clips_size()); }
- (NSInteger)pickedRow { return _mac->u.log_row_; }
- (void)setPickedRow:(NSInteger)row { _mac->u.log_row_ = static_cast<int>(row), _mac->u.reading_ = false, _mac->u.delete_until_ = 0, _mac->u.dirty_ = true; }
- (NSInteger)playingClip { return _mac->u.clip_playing_; }
- (float)playProgress { return _mac->u.snap_.play_length > 0 ? std::clamp(_mac->u.snap_.play_at / _mac->u.snap_.play_length, 0.f, 1.f) : 0; }
- (NSInteger)unread { return _mac->u.unread_; }
- (void)logEverywhere { _mac->key('a'); }
- (CGImageRef)copyPicture:(NSInteger)row {
    const Picture* p = _mac->picture(row);
    if (!p) return nullptr;
    std::vector<uint8_t> rgb = p->copy();
    rgb.resize(static_cast<size_t>(Picture::kWidth) * static_cast<size_t>(p->height) * 3);
    return image(rgb, Picture::kWidth, p->height);
}

// ---- options and help

- (NSArray<SDROption*>*)options { return _mac->options(); }
- (NSInteger)pickedOption { return kOptionRows[std::clamp(_mac->u.option_row_, 0, kOptions - 1)]; }
- (void)change:(NSInteger)row by:(NSInteger)d { _mac->change(static_cast<int>(row), static_cast<int>(d)); }
- (NSArray<NSString*>*)helpTitles { return list(kHelpHeads, kHelpPages); }
- (NSArray<SDRFact*>*)helpPage:(NSInteger)page {
    NSMutableArray* a = [NSMutableArray array];
    for (int i = 0; i < kHelpLines; ++i)
        if (kHelp[page][i][1]) [a addObject:fact(kHelp[page][i][0], kHelp[page][i][1])];
    return a;
}

// ---- the data itself

- (NSData*)wave { return floats(_mac->u.snap_.wave); }
- (float)symbolRate { return _mac->u.snap_.symbol_rate > 100 ? _mac->u.snap_.symbol_rate : _mac->u.last_symbols_; }
- (NSInteger)dataView { return _mac->u.data_view_; }

// ---- finder

- (float)huntLevel { return _mac->u.hunt_level_; }
- (float)huntBest { return _mac->u.hunt_peak_; }
- (NSArray<NSNumber*>*)huntTrace {
    NSMutableArray* a = [NSMutableArray array];
    for (float v : _mac->u.hunt_trace_) [a addObject:@(v)];
    return a;
}
- (BOOL)huntBeeps { return _mac->u.hunt_sound_ == 1; }
- (BOOL)overloaded { return _mac->u.snap_.clipping; }

// ---- weather pictures

- (NSString*)skyTitle { return str(_mac->sky_title()); }
- (NSString*)skyStatus {
    SDRInk ink;
    return str(_mac->sky_status(ink));
}
- (SDRInk)skyInk {
    SDRInk ink;
    _mac->sky_status(ink);
    return ink;
}
- (NSInteger)skyLines { return _engine->meteor().status().lines; }
- (CGImageRef)copySkyPicture {
    std::vector<uint8_t> rgb;
    const int lines = _engine->meteor().picture(rgb);
    return image(rgb, Meteor::kWidth, lines);
}

// ---- the receiver itself

- (NSString*)tuner { return str(rtl_info().tuner); }
- (NSArray<NSNumber*>*)gains {
    NSMutableArray* a = [NSMutableArray array];
    for (int g : rtl_info().gains) [a addObject:@(g)];
    return a;
}
- (NSInteger)gainInUse { return rtl_info().gain; }
- (void)setGain:(NSInteger)tenths automatic:(BOOL)automatic { rtl_settings.gain = automatic ? RtlSettings::kAuto : static_cast<int>(tenths), ++rtl_settings.serial; }
- (void)setBiasTee:(BOOL)on { rtl_settings.bias = on, ++rtl_settings.serial; }
- (void)setDirectSampling:(BOOL)on { rtl_settings.direct = on, ++rtl_settings.serial; }
@end
