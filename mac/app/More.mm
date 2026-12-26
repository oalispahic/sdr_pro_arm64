// The map, the scanner, the alerts, the deep scan, the last hours, the busy times and the places, for the
// Mac interface to draw. As in Radio.mm: each block says which drawing of the original it follows, and
// what the original keeps to its own files (texts, limits) is repeated here with a word on where from.
#include "Inside.h"

#include "big_map.h"
#include "radio_ids.h"
#include "sharp.h"

@implementation SDRRow
@end
@implementation SDRStation
@end
@implementation SDRShape
@end

namespace {
using View = Ui::View;
using Entry = Ui::Entry;
using MapPage = Ui::MapPage;
using DeepPage = Ui::DeepPage;
using Pick = ScanChoice::Kind;
using What = DeepScan::Stop::What;

long unix_now() { return static_cast<long>(std::time(nullptr)); }

SDRRow* row(NSInteger at, const std::string& name, const std::string& note = "", const std::string& tail = "", Rgb rgb = 0) {
    SDRRow* o = [SDRRow new];
    o.row = at;
    o.name = str(name), o.note = str(note), o.tail = str(tail);
    o.freqText = o.kind = @"";
    o.rgb = rgb;
    o.tailInk = SDRInkDim;
    o.ticked = -1;
    o.share = -1;
    return o;
}
void put_freq(SDRRow* o, double f) {
    o.freq = f;
    o.freqText = f > 0 ? str(mhz(f)) : @"";
}

// ---- as at the top of map_ui.cpp and places_ui.cpp

std::string far(double km) { return km < 1 ? fmt("%.0f m", std::round(km * 100) * 10) : fmt(km < 10 ? "%.1f km" : "%.0f km", km); }
Rgb station_ink(const Station& s) {
    if (s.live) return kAmber;
    if (s.kind == "Source" || s.kind == "Pager") return kRose;
    if (s.kind.rfind("DMR", 0) == 0) return kViolet;
    if (s.kind.rfind("TETRA", 0) == 0) return kCoral;
    if (s.kind == "Landing") return kAmber;
    if (s.kind.rfind("NXDN", 0) == 0 || s.kind.rfind("dPMR", 0) == 0) return kTeal;
    return s.kind == "Aircraft" || s.kind == "Ship" ? kSky : kMint;
}
std::string station_name(const Station& s) { return !s.title.empty() ? s.title : s.kind == "Aircraft" ? s.name.substr(0, s.name.find(' ')) : s.name; }
std::string station_when(const Station& s) {
    if (s.live) return s.slot >= 0 && s.kind == "DMR" ? "Now, slot " + std::to_string(s.slot + 1) : std::string("On the air");
    return unix_now() - s.heard < 60 ? "just now" : ago(unix_now() - s.heard);
}
NSData* places(const std::vector<Place>& v) {
    std::vector<double> d;
    for (const Place& p : v) d.push_back(p.lat), d.push_back(p.lon);
    return [NSData dataWithBytes:d.data() length:d.size() * sizeof(double)];
}
SDRShape* shape(const std::vector<Place>& p, Rgb rgb, float fill, float line, const std::string& text = "") {
    SDRShape* o = [SDRShape new];
    o.points = places(p);
    o.rgb = rgb, o.fill = fill, o.line = line, o.text = str(text);
    return o;
}
std::string near_town(Ui& u, const Place& p) {
    Town t;
    if (!u.map_.nearest(p, 60, t)) return place_text(p);
    const double km = km_between(t.at, p);
    return km < 1.5 ? "In " + t.name : far(km) + " " + compass_word(bearing(t.at, p)) + " of " + t.name;
}
Rgb heat_ink(int palette, float v) {
    const uint16_t p = heat(palette, v);
    return static_cast<Rgb>((p >> 11) * 255 / 31) << 16 | static_cast<Rgb>((p >> 5 & 63) * 255 / 63) << 8 | static_cast<Rgb>((p & 31) * 255 / 31);
}
bool turned(Ui& u, double& deg, double& give) { return u.turn_way_ >= Turn::kWays && u.turn_.fit(deg, give); }

// ---- as at the top of scan_ui.cpp

std::string party_name(const Party& p) { return !p.sign.empty() ? p.sign : p.from ? "Radio " + std::to_string(p.from) : "Someone"; }
std::string group_of(const Party& p) {
    if (!p.to) return "";
    return p.net == Net::Tetra ? TetraDecoder::who(p.to, p.group) : (p.group ? "talkgroup " : "radio ") + std::to_string(p.to);
}

// ---- as at the top of deep_ui.cpp and past_ui.cpp

constexpr int kTimes[] = {5, 15, 30, 60, 120, 240, 480, 720};  // minutes
std::string time_name(int m) { return m < 60 ? std::to_string(m) + " minutes" : m == 60 ? "1 hour" : std::to_string(m / 60) + " hours"; }
std::string time_left(long s) {
    if (s < 60) return std::to_string(s) + " s left";
    if (s < 3600) return std::to_string((s + 59) / 60) + " min left";
    return std::to_string(s / 3600) + " h " + std::to_string(s % 3600 / 60) + " min left";
}
const char* const kKeeps[] = {"Nothing", "Messages", "Messages and voices"};
constexpr int kPastRows = 100;                       // of the original's picture
constexpr int kPastScales[] = {2, 6, 20, 60, 144};  // seconds in one of its rows
const char* const kPastNames[] = {"3 minutes", "10 minutes", "Half an hour", "An hour and a half", "4 hours"};

ScanChoice deep_or_all(Ui& u) { return u.store_.exists(u.deep_choice_) ? u.deep_choice_ : ScanChoice{}; }

SDRRow* choice_row(Ui& u, NSInteger at, const ScanChoice& w) {
    const size_t have = u.store_.channels(w).size(), whole = u.store_.channels(w, true).size();
    SDRRow* o = row(at, u.choice_name(w), "", counted(have, "channel", "channels") + (whole > have ? ", " + std::to_string(whole - have) + " left out" : ""), w.kind == Pick::Label ? label_ink(w.name) : w.kind == Pick::List ? kText : kAmber);
    o.kind = w.kind == Pick::Label ? @"Label" : w.kind == Pick::List ? @"Scan list" : @"";
    return o;
}
}  // namespace

@implementation SDRMap {
    std::unique_ptr<BigMap> _map;
}
- (instancetype)init {
    if ((self = [super init])) _map = std::make_unique<BigMap>(std::string(NSBundle.mainBundle.resourcePath.fileSystemRepresentation ?: "") + "/map");
    return self;
}
- (BOOL)ready { return _map->ready(); }
- (CGImageRef)copyLat:(double)lat lon:(double)lon per:(double)km width:(double)w height:(double)h scale:(double)scale number:(NSInteger)n {
    return _map->draw({lat, lon, km, w, h, scale}, [&] { return self.wanted != n; });
}
@end

@implementation SDRRadio (More)

// ---- the original's own drawing, sharp

static Sharp& pen() {
    static Sharp s(std::string(NSBundle.mainBundle.resourcePath.fileSystemRepresentation ?: "") + "/fonts");
    return s;
}
- (CGImageRef)copyOriginal:(double)scale {
    Ui& u = self.ui;
    // Those two this app shows by itself.
    const long toast = u.toast_until_, banner = u.banner_until_;
    u.toast_until_ = u.banner_until_ = 0;
    CGImageRef image = pen().draw(self.canvas, scale, 0, Canvas::H, [&](Canvas& c) { u.draw(c); });
    u.toast_until_ = toast, u.banner_until_ = banner;
    return image;
}
- (CGImageRef)copyListening:(double)scale {
    static Sharp own(std::string(NSBundle.mainBundle.resourcePath.fileSystemRepresentation ?: "") + "/fonts");  // of another size, so with its own picture
    Ui& u = self.ui;
    return own.draw(self.canvas, scale, 21, 154, [&](Canvas& c) { c.unclip(), c.clear(kInk), u.draw_explore(c); });
}

// ---- things to choose from while typing: draw_town, draw_labels, draw_place_entry

- (NSArray<SDRRow*>*)entryRows {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    if (u.entry_ == Entry::Town) {
        for (size_t i = 0; i < u.towns_.size(); ++i) [out addObject:row(static_cast<NSInteger>(i), u.towns_[i].name, "", u.towns_[i].in, u.towns_[i].street ? kMint : kSky)];
    } else if (u.entry_ == Entry::Labels) {
        const std::vector<std::string> all = u.label_choices(), used = u.store_.labels();
        const int at = u.store_.find_bookmark(u.label_freq_, 1);
        for (size_t i = 0; i < all.size() && at >= 0; ++i) {
            const bool there = std::find(used.begin(), used.end(), all[i]) != used.end();
            SDRRow* o = row(static_cast<NSInteger>(i), all[i], "", there ? counted(u.store_.channels({Pick::Label, all[i]}, true).size(), "bookmark", "bookmarks") : "an idea", label_ink(all[i]));
            o.ticked = u.store_.bookmarks[static_cast<size_t>(at)].labelled(all[i]);
            o.faint = !there;
            [out addObject:o];
        }
        [out addObject:row(static_cast<NSInteger>(all.size()), "New label")];
    } else if (u.entry_ == Entry::PlaceCopy) {
        const size_t n = u.store_.bookmarks.size();
        [out addObject:row(0, "Empty lists", "Best for another town: other signals")];
        [out addObject:row(1, "A copy of " + counted(n, "bookmark", "bookmarks"), "From " + u.store_.here().name + ", which keeps its own")];
    } else if (u.entry_ == Entry::PlaceFar) {
        const Site* s = u.store_.site(u.where_site_);
        const Site* near = u.store_.site(u.near_place({u.draft_.lat, u.draft_.lon}, u.where_site_));
        if (near) [out addObject:row(0, "Go to " + near->name, "You have a place there already")];
        else [out addObject:row(0, "Make it a new place", "It gets its own bookmarks and log")];
        if (s) [out addObject:row(1, "Move " + s->name + " there", "Its bookmarks and log move along")];
    }
    return out;
}
- (NSInteger)pickedEntryRow { return self.ui.entry_ == Entry::Town ? self.ui.town_row_ : self.ui.entry_ == Entry::Labels ? self.ui.label_row_ : -1; }
- (void)setPickedEntryRow:(NSInteger)i {
    if (self.ui.entry_ == Entry::Town) self.ui.town_row_ = static_cast<int>(i);
    if (self.ui.entry_ == Entry::Labels) self.ui.label_row_ = static_cast<int>(i);
    self.ui.dirty_ = true;
}
- (NSInteger)whoKind {
    const std::string& t = self.ui.text_;
    return std::any_of(t.begin(), t.end(), [](char ch) { return ch < '0' || ch > '9'; }) ? 2 : self.ui.who_kind_;
}
- (void)setWhoKind:(NSInteger)k { self.ui.who_kind_ = static_cast<int>(k), self.ui.dirty_ = true; }

// ---- the map: draw_map, draw_marks, draw_where, draw_turn and draw_source

- (BOOL)mapReady { return self.ui.map_.ready(); }
- (BOOL)mapEverywhere { return self.ui.map_all_ || self.ui.deep_on(); }
- (BOOL)mapHome { return self.ui.has_home(); }
- (NSInteger)mapPage { return static_cast<NSInteger>(self.ui.map_page_); }
- (NSString*)mapKey {
    Ui& u = self.ui;
    const size_t taken = u.map_page_ == MapPage::Source ? u.bearings_.on(u.set_.freq).size() : 0;
    return str(std::to_string(static_cast<int>(u.map_page_)) + "|" + u.map_pick_ + "|" + (self.mapEverywhere ? "all" : mhz(u.set_.freq)) + "|" + std::to_string(taken));
}
- (double)mapZoom { return self.ui.map_page_ == MapPage::Where ? 0 : self.ui.map_km_; }
- (double)mapLat { return self.ui.map_wanted().middle.lat; }
- (double)mapLon { return self.ui.map_wanted().middle.lon; }
// What the original fits into the part of its screen that is free, or what was zoomed to.
- (double)mapAcross {
    const MapView v = self.ui.map_wanted();
    return self.ui.map_page_ == MapPage::Where ? v.km : v.km * (v.cx < 160 ? 170 : 270) / 320;
}
- (double)mapDown { return self.ui.map_page_ == MapPage::Where ? 0 : self.ui.map_wanted().km * 96 / 320; }
- (double)homeLat { return self.ui.set_.home_lat; }
- (double)homeLon { return self.ui.set_.home_lon; }
- (NSArray<SDRStation*>*)stations {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    const Place me{u.set_.home_lat, u.set_.home_lon};
    for (const Station* p : u.map_list()) {
        const Station& s = *p;
        SDRStation* o = [SDRStation new];
        o.ident = str(s.name);
        o.name = str(station_name(s));
        o.rgb = station_ink(s);
        o.placed = s.placed, o.live = s.live, o.picked = s.name == u.map_pick_;
        o.fresh = s.live || (s.kind != "Source" && s.kind != "Landing" && unix_now() - s.heard < 6);
        o.lat = s.at.lat, o.lon = s.at.lon;
        const size_t n = s.track.size();
        o.course = s.kind == "Aircraft" ? n > 1 ? bearing(s.track[n - 2].at, s.track[n - 1].at) : 45 : s.course;
        o.symbol = s.kind == "Aircraft" ? SDRSymbolAircraft : s.kind == "Ship" && s.course >= 0 ? SDRSymbolShip : s.kind == "Balloon" ? SDRSymbolBalloon : s.kind == "Landing" ? SDRSymbolLanding : s.home ? SDRSymbolHome : s.kind == "Source" ? SDRSymbolSource : SDRSymbolDot;
        std::vector<Place> track;
        if (n > 1 && !s.home)
            for (const auto& t : s.track) track.push_back(t.at);
        o.track = places(track);
        o.note = str(!s.placed ? s.kind + ", no place sent" : s.home ? "Home town: " + s.town : u.has_home() ? s.kind + ", " + far(km_between(me, s.at)) + " " + compass_short(bearing(me, s.at)) : s.kind);
        o.tail = str(station_when(s));
        [out addObject:o];
    }
    return out;
}
- (NSString*)pickedStation { return str(self.ui.map_pick_); }
- (void)setPickedStation:(NSString*)name {
    Ui& u = self.ui;
    u.map_pick_ = name.UTF8String;
    if (u.map_page_ == MapPage::Station) {
        if (u.map_pick_.empty()) u.map_page_ = MapPage::Live;
        u.map_km_ = 0;
    }
    u.dirty_ = true;
}
- (BOOL)mapPickedSource {
    const Station* s = self.ui.map_pick_.empty() ? nullptr : self.ui.stations_.find(self.ui.map_pick_);
    return s && s->kind == "Source";
}
- (NSString*)mapTitle {
    Ui& u = self.ui;
    double deg = 0, give = 0;
    switch (u.map_page_) {
        case MapPage::Station: {
            const Station* s = u.stations_.find(u.map_pick_);
            return s ? str(station_name(*s)) : @"";
        }
        case MapPage::Where: {
            if (u.where_for_turn_ || u.where_for_level_) return @"Where are you standing now?";
            const Site* s = u.where_site_ < 0 ? &u.store_.here() : u.where_site_ ? u.store_.site(u.where_site_) : nullptr;
            return s ? str("Where is " + s->name + "?") : @"Where is the new place?";
        }
        case MapPage::Turn:
            if (turned(u, deg, give)) return str("From the " + compass_word(deg));
            if (u.turn_way_ >= Turn::kWays) return @"No clear side";
            return str("Face " + compass_word(u.turn_way_ * 45.));
        case MapPage::Source: {
            const Fix& f = u.bearings_.fix(u.set_.freq);
            return f.ok ? @"Probably here" : u.bearings_.on(u.set_.freq).size() < 2 ? @"One more" : @"Not clear yet";
        }
        default: return @"";
    }
}
- (NSString*)mapText {
    Ui& u = self.ui;
    double deg = 0, give = 0;
    switch (u.map_page_) {
        case MapPage::Station: {
            const Station* s = u.stations_.find(u.map_pick_);
            if (!s) return @"";
            const ShipFix ship = s->kind == "Ship" ? read_ship(s->text) : ShipFix{};
            return str(s->kind == "Source" ? "Found by direction" : s->kind == "Landing" ? "If it bursts at 30 km" : !ship.kind.empty() ? ship.kind : s->kind == "DMR data" ? "DMR" : s->kind == "TETRA data" ? "TETRA" : s->kind);
        }
        case MapPage::Where: {
            const std::string on = u.street_text(u.where_, 120), near = near_town(u, u.where_);
            return str(on.empty() ? near : on + ". " + near);
        }
        case MapPage::Turn:
            if (turned(u, deg, give)) return str(fmt("%.0f\x7F, give or take ", deg) + fmt("%.0f\x7F", give));
            if (u.turn_way_ >= Turn::kWays) return @"";
            return str(std::to_string(u.turn_way_) + " of 8 taken. " + (u.snap_.snr > 4 ? "Strength now " + fmt("%.0f dB", u.snap_.snr) : std::string("Nothing on the air now")));
        case MapPage::Source: {
            const Fix& f = u.bearings_.fix(u.set_.freq);
            if (!f.ok) return @"";
            const std::string on = f.major < 0.6 ? u.street_text(f.at, 150) : "";
            return str((on.empty() ? near_town(u, f.at) : on) + ". Within " + (f.major < 0.95 ? fmt("%.0f m", std::max(20., std::round(f.major * 100) * 10)) : far(f.major)) + ".");
        }
        default: return @"";
    }
}
- (NSString*)mapNote {
    Ui& u = self.ui;
    double deg = 0, give = 0;
    switch (u.map_page_) {
        case MapPage::Where:
            return u.level_since_ ? str("Turn round slowly, once. " + (u.snap_.snr > 3 ? fmt("%.0f dB", u.snap_.snr) : std::string("Quiet"))) : @"Drag the map until the cross is on the spot, or click the spot. The arrow keys move it a little.";
        case MapPage::Turn:
            if (turned(u, deg, give)) return @"Take another from a place well to the side. Where the lines meet is the source.";
            if (u.turn_way_ >= Turn::kWays)
                return u.turn_.count() < 5 ? @"Too few directions had a signal. Try when somebody talks for longer." : @"It is about as strong all round. Walls and cars send it back from everywhere. Try in the open, or closer.";
            if (u.turning_since_) return @"Stand still, measuring.";
            return u.turn_way_ ? @"Turn to face this way with the antenna held to your chest. Your body blocks what comes from behind, so it is strongest when you face the source."
                               : @"Hold the antenna to your chest and face north; a phone's compass shows it. Do this outside, away from walls and cars.";
        case MapPage::Source: {
            const auto all = u.bearings_.on(u.set_.freq);
            const Fix& f = u.bearings_.fix(u.set_.freq);
            const auto ways = std::count_if(all.begin(), all.end(), [](const Bearing& b) { return b.give > 0; });
            std::string s;
            if (!f.ok) s = ways == 0 ? "Measure in three or more places, or take a direction. " : ways == 1 ? "Go well to the side of this line and take another. " : "The lines hardly cross. Take one from further to the side. ";
            if (u.snap_.live.here && u.snap_.live.repeater) s += "This is a repeater: you find its mast, not who talks.";
            else s += f.ok && f.major < 3 ? "Go there and measure the strength in a few streets. It gets louder as you get close." : "Each one from a new place makes the area smaller.";
            return str(s);
        }
        default: return @"";
    }
}
- (NSString*)mapHint {  // where nobody is on it yet
    Ui& u = self.ui;
    return u.has_home() ? @"They appear when they talk or send a position. Good places to listen: 144.800, 131.725, a DMR repeater." : @"First tell the map where you are, with Places. Then listen to 144.800, 131.725 or a DMR repeater: whoever talks or sends a position appears here.";
}
- (SDRInk)mapInk {
    Ui& u = self.ui;
    const Station* s = u.map_page_ == MapPage::Station ? u.stations_.find(u.map_pick_) : nullptr;
    return s ? ink_of(station_ink(*s)) : SDRInkAmber;
}
- (NSArray<SDRFact*>*)mapFacts {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    auto add = [&](const std::string& a, const std::string& b) { [out addObject:fact(a, b)]; };
    if (u.map_page_ == MapPage::Source) {
        const auto all = u.bearings_.on(u.set_.freq);
        const auto ways = std::count_if(all.begin(), all.end(), [](const Bearing& b) { return b.give > 0; });
        add("Frequency", mhz(u.set_.freq) + " MHz");
        add("Directions", std::to_string(ways));
        add("Strengths", std::to_string(static_cast<long>(all.size()) - ways));
        return out;
    }
    const Station* p = u.map_page_ == MapPage::Station ? u.stations_.find(u.map_pick_) : nullptr;
    if (!p) return out;
    const Station& s = *p;
    const ShipFix ship = s.kind == "Ship" ? read_ship(s.text) : ShipFix{};
    const Place me{u.set_.home_lat, u.set_.home_lon};
    add(s.kind == "Landing" ? "Worked out" : "Last heard", station_when(s));
    if (s.freq > 0) add("Frequency", mhz(s.freq) + " MHz");
    if (!s.placed) add("Place", "Not known");
    else if (u.has_home()) add("From you", far(km_between(me, s.at)) + " " + compass_word(bearing(me, s.at)));
    if (s.home) add("Registered in", s.town);
    if (!ship.state.empty()) add("Now", ship.state);
    else if (ship.kmh >= 0) add("Speed", ship.kmh > 0 ? fmt("%.0f km/h ", ship.kmh) + (ship.course >= 0 ? compass_word(ship.course) : "") : "stopped");
    if (!ship.bound.empty()) add("Bound for", ship.bound);
    if (s.reports > 1) add("Reports", std::to_string(s.reports));
    if (s.placed && !s.home) {
        if (const std::string on = u.street_text(s.at, 150); !on.empty()) add("Street", on);
        add("Position", place_text(s.at));
    }
    if (!s.text.empty() && s.kind != "Ship") add(s.kind == "Landing" ? "Lands" : "It said", s.text);
    return out;
}
- (NSArray<SDRShape*>*)mapShapes {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    if (u.map_page_ != MapPage::Source) return out;
    const auto all = u.bearings_.on(u.set_.freq);
    const Fix& f = u.bearings_.fix(u.set_.freq);
    double low = 1e9, high = -1e9;
    for (const Bearing& b : all)
        if (b.level > 0) low = std::min(low, b.level), high = std::max(high, b.level);
    static const Rgb inks[] = {kSky, kMint, kViolet, kAmber};
    for (size_t i = 0; i < all.size(); ++i) {
        const Bearing& b = all[i];
        if (b.give <= 0) {  // a strength: hot where it is loud, and its number
            const float hot = high > low ? static_cast<float>((b.level - low) / (high - low)) : 0.5f;
            [out addObject:shape({b.from}, heat_ink(u.set_.palette, 0.35f + 0.6f * hot), 1, 0, fmt("%.0f dB", b.level))];
            continue;
        }
        const double reach = f.ok ? km_between(b.from, f.at) + f.major * 1.6 : std::max(2., u.map_wanted().km * 0.45);
        std::vector<Place> wedge{b.from};
        for (int k = -8; k <= 8; ++k) wedge.push_back(go_from(b.from, b.degrees + b.give * k / 8, reach));
        [out addObject:shape(wedge, inks[i % 4], 0.18f, 0)];
        [out addObject:shape({b.from, go_from(b.from, b.degrees, reach)}, inks[i % 4], 0, 1.8f)];
        [out addObject:shape({b.from}, inks[i % 4], 1, 0, std::to_string(i + 1))];
    }
    if (f.ok) {
        std::vector<Place> area;
        for (int k = 0; k < 48; ++k) {
            const double a = k * 2 * M_PI / 48, n = f.major * std::cos(a), w = f.minor * std::sin(a), t = f.angle * M_PI / 180;
            const double north = n * std::cos(t) - w * std::sin(t), east = n * std::sin(t) + w * std::cos(t);
            area.push_back({f.at.lat + north / 111.19, f.at.lon + east / 111.19 / std::cos(f.at.lat * M_PI / 180)});
        }
        [out addObject:shape(area, u.on_air() && millis() / 400 % 2 ? kText : kAmber, 0.4f, 1.8f)];
    }
    return out;
}
- (void)setWhereLat:(double)lat lon:(double)lon km:(double)km {
    Ui& u = self.ui;
    if (u.map_page_ != MapPage::Where || u.level_since_) return;
    u.where_ = {std::clamp(lat, -85., 85.), std::clamp(lon, -180., 180.)};
    u.where_km_ = std::clamp(km, 0.25, 5000.);
    u.dirty_ = true;
}
- (BOOL)whereNew { return self.ui.where_site_ == 0; }
- (BOOL)whereTurn { return self.ui.where_for_turn_; }
- (BOOL)whereLevel { return self.ui.where_for_level_; }
- (float)measuring {
    Ui& u = self.ui;
    if (u.map_page_ == MapPage::Where && u.level_since_) return std::clamp(static_cast<float>(millis() - u.level_since_) / 6000, 0.f, 1.f);
    if (u.map_page_ == MapPage::Turn && u.turning_since_) return std::clamp(static_cast<float>(millis() - u.turning_since_) / 1600, 0.f, 1.f);
    return -1;
}
- (BOOL)turnDone { return self.ui.turn_way_ >= Turn::kWays; }
- (BOOL)turnAny { return self.ui.turn_.count() > 0; }
- (BOOL)turnFound {
    double a = 0, b = 0;
    return turned(self.ui, a, b);
}
- (double)turnDegrees {
    double a = 0, b = 0;
    return turned(self.ui, a, b) ? a : self.ui.turn_way_ * 45.;
}
- (NSInteger)turnWay { return self.ui.turn_way_; }
- (NSArray<NSNumber*>*)turnLevels {
    const Turn& t = self.ui.turn_;
    float hi = -1e9f, lo = 1e9f;
    for (int i = 0; i < Turn::kWays; ++i)
        if (t.taken[i]) lo = std::min(lo, t.level[i]), hi = std::max(hi, t.level[i]);
    const float span = std::max(6.f, hi - lo);
    NSMutableArray* out = [NSMutableArray array];
    for (int i = 0; i < Turn::kWays; ++i) [out addObject:@(t.taken[i] ? std::clamp(1 - (hi - t.level[i]) / span, 0.f, 1.f) : -1.f)];
    return out;
}

// ---- the scanner: draw_scan

- (BOOL)scanOn { return self.ui.scanner_; }
- (BOOL)scanLive { return self.ui.scanner_ && self.ui.stay_.talking(); }
- (BOOL)scanStopped { return self.ui.scanner_ && (self.ui.stay_.busy() || self.ui.scan_held_); }
- (BOOL)scanHeld { return self.ui.scan_held_; }
- (BOOL)scanGroup {
    const Party& p = self.ui.stay_.call();
    return self.ui.scanner_ && self.ui.stay_.busy() && p.to && p.group && p.net != Net::Any;
}
- (NSString*)scanWhat {
    Ui& u = self.ui;
    return str(u.choice_name(u.store_.scan_list.what) + ", " + counted(u.store_.channels(u.store_.scan_list.what).size(), "channel", "channels"));
}
- (NSString*)scanState {
    Ui& u = self.ui;
    if (!u.scanner_) return @"stopped";
    return self.scanLive ? @"on the air" : u.stay_.busy() ? @"waiting for a reply" : u.scan_held_ ? @"staying here" : u.on_priority_ ? @"priority" : @"listening";
}
- (NSString*)scanFreqText { return str(mhz(self.ui.set_.freq)); }
- (NSString*)scanName {
    Ui& u = self.ui;
    if (u.scan_followed_ > 0) return str("Followed from " + mhz(u.scan_followed_));
    const int bm = u.store_.find_bookmark(u.set_.freq, 1500);
    return str(bm >= 0 ? u.store_.bookmarks[static_cast<size_t>(bm)].name : quick_label(u.set_.freq, 0));
}
- (NSString*)scanWho {
    Ui& u = self.ui;
    const bool live = self.scanLive;
    if (!u.scanner_) return @"Not scanning";
    std::string who;
    if (u.stay_.busy() && !u.stops_.empty() && std::fabs(u.stops_.front().freq - u.set_.freq) < 1) {
        const Party& p = u.stay_.call();
        who = live && p.net != Net::Any && !p.from && p.sign.empty() ? "Someone" : u.stops_.front().who;  // it may be another one now
    }
    if (who.empty()) who = live ? "Someone is talking" : u.stay_.busy() ? "Quiet for a moment" : u.snap_.open && u.snap_.tuned == u.set_.freq ? "Checking a signal" : "Nobody talking";
    return str(who);
}
- (NSString*)scanTo {
    Ui& u = self.ui;
    if (!u.scanner_) return @"It goes round your bookmarks and stops wherever somebody talks.";
    return u.stay_.busy() && !u.stops_.empty() && std::fabs(u.stops_.front().freq - u.set_.freq) < 1 && !u.stops_.front().to.empty() ? str("to " + u.stops_.front().to) : @"";
}
- (NSString*)scanCalls {
    const auto s = self.ui.store_.scan_list.stops;
    return s == CallFilter::Stops::All ? @"every call" : s == CallFilter::Stops::List ? @"only my list" : @"left out";
}
- (NSArray<SDRRow*>*)scanChannels {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    for (size_t i : u.store_.channels(u.store_.scan_list.what, true)) {
        const Bookmark& b = u.store_.bookmarks[i];
        const auto at = u.scan_heard_.find(std::lround(b.freq / 1000));
        const bool lately = at != u.scan_heard_.end() && millis() - at->second < 600000;
        SDRRow* o = row(static_cast<NSInteger>(i), b.name);
        put_freq(o, b.freq);
        o.here = u.scanner_ && std::fabs(b.freq - u.set_.freq) < 1;
        o.muted = u.store_.skipped(b.freq);
        o.bell = std::fabs(u.store_.scan_list.priority - b.freq) < 1;
        o.tail = o.muted ? @"left out" : lately ? str(ago((millis() - at->second) / 1000)) : @"";
        o.tailInk = lately ? SDRInkMint : SDRInkDim;
        [out addObject:o];
    }
    return out;
}
- (NSArray<SDRRow*>*)scanStops {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    for (size_t i = 0; i < u.stops_.size(); ++i) {
        const Ui::Stop& s = u.stops_[i];
        const int b = u.store_.find_bookmark(s.freq, 1500);
        const std::string label = b >= 0 ? u.store_.bookmarks[static_cast<size_t>(b)].name : quick_label(s.freq, 0);
        SDRRow* o = row(static_cast<NSInteger>(i), s.who.empty() ? label : s.who + (s.to.empty() ? "" : " to " + s.to), s.who.empty() ? "" : label, clock_of(static_cast<float>(s.until - s.from) / 1000));
        o.kind = str(clock_text(s.time, "%H:%M:%S", "%d %b %H:%M"));
        put_freq(o, s.freq);
        [out addObject:o];
    }
    return out;
}
- (void)listenTo:(SDRRow*)r {
    Ui& u = self.ui;
    if (u.scanner_) u.scanner_stop();
    const int b = u.store_.find_bookmark(r.freq, 1500);
    u.log_tune(r.freq, b >= 0 ? u.store_.bookmarks[static_cast<size_t>(b)].mode : band_at(r.freq).mode);
}

// ---- what to scan: draw_lists

- (NSString*)listEdited {
    const auto& l = self.ui.store_.scan_list.lists;
    const int at = self.ui.list_edit_;
    return at >= 0 && at < static_cast<int>(l.size()) ? str(l[static_cast<size_t>(at)].name) : nil;
}
- (NSArray<SDRRow*>*)lists {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    if (self.listEdited) {
        const NamedList& l = u.store_.scan_list.lists[static_cast<size_t>(u.list_edit_)];
        const std::vector<std::string> labels = u.store_.labels();
        NSInteger at = 0;
        for (const std::string& x : labels) {
            SDRRow* o = row(at++, x, "Everything with this label", counted(u.store_.channels({Pick::Label, x}, true).size(), "channel", "channels"), label_ink(x));
            o.ticked = std::find(l.labels.begin(), l.labels.end(), x) != l.labels.end();
            [out addObject:o];
        }
        for (const Bookmark& b : u.store_.bookmarks) {
            const bool own = std::any_of(l.freqs.begin(), l.freqs.end(), [&](double f) { return std::fabs(f - b.freq) < 1; });
            const bool through = std::any_of(l.labels.begin(), l.labels.end(), [&](const std::string& x) { return b.labelled(x); });
            SDRRow* o = row(at++, b.name, "", through ? "in by its label" : "");
            put_freq(o, b.freq);
            o.ticked = own || through;
            o.faint = through && !own;
            [out addObject:o];
        }
        return out;
    }
    NSInteger at = 0;
    for (const ScanChoice& w : u.scan_choices()) {
        SDRRow* o = choice_row(u, at++, w);
        o.here = w == u.store_.scan_list.what;
        [out addObject:o];
    }
    [out addObject:row(at, "New scan list", "Made of labels and single bookmarks")];
    return out;
}
- (NSInteger)pickedList { return self.ui.list_row_; }
- (void)setPickedList:(NSInteger)i { self.ui.list_row_ = static_cast<int>(i), self.ui.delete_until_ = 0, self.ui.dirty_ = true; }
- (BOOL)listOwn {
    const auto all = self.ui.scan_choices();
    const size_t at = static_cast<size_t>(self.ui.list_row_);
    return at < all.size() && all[at].kind == Pick::List;
}

// ---- alerts: draw_alerts

- (NSInteger)alertsTab { return self.ui.alerts_tab_; }
- (void)setAlertsTab:(NSInteger)i { self.ui.alerts_tab_ = static_cast<int>(i), self.ui.alerts_row_ = 0, self.ui.delete_until_ = 0, self.ui.dirty_ = true; }
- (BOOL)alertsRing { return self.ui.set_.chime; }
- (BOOL)alertIsBookmark { return !self.ui.alerts_tab_ && self.ui.alerts_row_ >= static_cast<int>(self.ui.store_.wanted.size()); }
- (NSInteger)pickedAlert { return self.ui.alerts_row_; }
- (void)setPickedAlert:(NSInteger)i { self.ui.alerts_row_ = static_cast<int>(i), self.ui.delete_until_ = 0, self.ui.dirty_ = true; }
- (NSString*)alertsEmpty { return @[ @"No alerts set yet", @"Nobody heard yet", @"No alerts yet" ][static_cast<NSUInteger>(self.ui.alerts_tab_)]; }
- (NSString*)alertsNote {
    return @[ @"For somebody: press New and type a talkgroup, a radio number or a callsign, or pick one under Heard lately. For a frequency: press A on it in Bookmarks. You are told when it comes on the air on a channel being received.",
              @"Everybody who talks on DMR and TETRA, or sends a position, is listed here until the app closes. Enter puts one on your list.",
              @"What your list has caught since the app was opened. It hears what the receiver is tuned to, so use the scanner to cover several channels." ][static_cast<NSUInteger>(self.ui.alerts_tab_)];
}
- (NSArray<SDRRow*>*)alerts {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    NSInteger at = 0;
    if (u.alerts_tab_ == 2) {
        for (const AlertBook::Hit& h : u.book_.hits()) {
            // The entry itself is one side of the call, so the other one is what is new.
            const std::string to = group_of(h.party), other = h.channel ? h.text : h.kind == Wanted::Kind::Group ? party_name(h.party) : to.empty() ? h.text : "to " + to;
            SDRRow* o = row(at++, h.who, other);
            put_freq(o, h.party.freq);
            o.kind = str(clock_text(h.time, "%H:%M:%S", "%d %b %H:%M"));
            [out addObject:o];
        }
        return out;
    }
    auto wanted = [&](const Wanted& w) {
        std::string sub = w.name.empty() ? "" : w.label();
        if (w.net != Net::Any) sub += (sub.empty() ? "" : ", ") + std::string(w.net == Net::Dmr ? "DMR" : "TETRA");
        SDRRow* o = row(at++, w.name.empty() ? w.label() : w.name, sub, "", w.kind == Wanted::Kind::Group ? kSky : w.kind == Wanted::Kind::Radio ? kViolet : kMint);
        o.kind = w.kind == Wanted::Kind::Group ? @"Group" : w.kind == Wanted::Kind::Radio ? @"Radio" : @"Callsign";
        return o;
    };
    if (u.alerts_tab_ == 1) {
        for (const HeardList::Item& h : u.heard_.list()) {
            SDRRow* o = wanted(h.what);
            const bool on = u.wanted_at(h.what) >= 0;
            put_freq(o, h.freq);
            o.here = on;
            o.tail = str(ago((millis() - h.at) / 1000));
            [out addObject:o];
        }
        return out;
    }
    for (const Wanted& w : u.store_.wanted) {
        SDRRow* o = wanted(w);
        o.bell = w.alert;
        o.muted = w.skip;
        o.tail = w.skip ? @"scan leaves it out" : @"scan stops for it";
        o.tailInk = w.skip ? SDRInkRose : SDRInkDim;
        [out addObject:o];
    }
    for (const size_t i : u.belled()) {
        const Bookmark& b = u.store_.bookmarks[i];
        SDRRow* o = row(at++, b.name, "", "", kAmber);
        o.kind = @"Bookmark";
        o.bell = YES;
        put_freq(o, b.freq);
        [out addObject:o];
    }
    return out;
}

// ---- the deep scan: draw_deep, draw_deep_where and draw_deep_card

- (BOOL)deepOn { return self.ui.deep_on(); }
- (BOOL)deepPaused { return self.ui.deep_.paused(); }
- (NSInteger)deepPage { return static_cast<NSInteger>(self.ui.deep_page_); }
- (void)setDeepPage:(NSInteger)p { self.ui.deep_page_ = static_cast<DeepPage>(p), self.ui.deep_row_ = self.ui.deep_where_row_ = 0, self.ui.dirty_ = true; }
- (NSArray<NSString*>*)deepTimes {
    NSMutableArray* a = [NSMutableArray array];
    for (int m : kTimes) [a addObject:str(time_name(m))];
    return a;
}
- (NSArray<NSString*>*)deepKeeps { return @[ @(kKeeps[0]), @(kKeeps[1]), @(kKeeps[2]) ]; }
- (void)deepSet { self.ui.settings_at_ = millis() + 1500, self.ui.dirty_ = true; }
- (NSInteger)deepTime { return self.ui.set_.deep_time; }
- (void)setDeepTime:(NSInteger)i { self.ui.set_.deep_time = static_cast<int>(i), [self deepSet]; }
- (NSInteger)deepKeep { return self.ui.set_.deep_keep; }
- (void)setDeepKeep:(NSInteger)i { self.ui.set_.deep_keep = static_cast<int>(i), [self deepSet]; }
- (BOOL)deepKnown { return self.ui.set_.deep_known; }
- (void)setDeepKnown:(BOOL)on { self.ui.set_.deep_known = on, [self deepSet]; }
- (BOOL)deepBookmarks { return self.ui.deep_bookmarks_; }
- (void)setDeepBookmarks:(BOOL)on { self.ui.deep_bookmarks_ = on, self.ui.deep_where_row_ = 0, self.ui.dirty_ = true; }
- (NSString*)deepWhere { return str(self.ui.deep_where_name()); }
- (NSString*)deepTimeNote {
    Ui& u = self.ui;
    double span = 0;
    for (const auto& [lo, hi] : deep_ranges(u.set_.deep_off)) span += hi - lo;
    const int m = kTimes[std::clamp(u.set_.deep_time, 0, 7)];
    if (!u.deep_bookmarks_ && span > 200e6 && m < 15) return str("So much in " + time_name(m) + " is only a first look. 30 minutes or more finds much more.");
    return @"It works out what each signal is, and you can do other things meanwhile. Longer finds more.";
}
- (NSString*)deepKnownNote {
    Ui& u = self.ui;
    return u.set_.deep_known ? str(counted(u.store_.bookmarks.size(), "bookmark is", "bookmarks are") + " passed over, so only what is new to you is listed.") : @"Your bookmarks are looked at like everything else.";
}
- (NSString*)deepKeepNote {
    return @[ @"Only what each signal is. Nothing that is said or sent there is saved.", @"What can be read is saved: sensors, ships, pagers, who calls whom. It is listed with each signal.",
              @"Talking is recorded too, up to 5 times on each signal. When the log is full, the oldest make room." ][static_cast<NSUInteger>(std::clamp(self.ui.set_.deep_keep, 0, 2))];
}
- (NSInteger)deepSkips { return static_cast<NSInteger>(self.ui.store_.scan_list.deep_skip.size()); }
- (void)deepForgetSkips { self.ui.store_.scan_list.deep_skip.clear(), self.ui.store_.save_scan_list(), self.ui.toast("Nothing is skipped any more", 1800); }
- (NSString*)deepLeft { return str((self.ui.deep_.paused() ? "waiting, " : "") + time_left(self.ui.deep_.left(millis()))); }
- (NSString*)deepNow {
    Ui& u = self.ui;
    if (u.deep_.paused()) return @"Waiting: the receiver is yours";
    if (u.snap_.calibrating) return @"Checking the tuning";
    if (u.deep_stop_.what == What::Sweep) return str((u.deep_.sweeps() ? "Again: " : "Sweeping: ") + std::string(band_at(u.snap_.scan_at).name));
    if (!u.deep_look_.signal) return @"Nothing at the moment";
    const DeepAnswer a = deep_answer(u.deep_look_);
    return str(a.name + (a.detail.empty() ? "" : ", " + a.detail));
}
- (NSString*)deepNowNote {
    Ui& u = self.ui;
    if (u.deep_.paused()) return @"Enter goes on where it was";
    if (u.snap_.calibrating) return @"On a phone mast, about two seconds";
    if (u.deep_stop_.what == What::Sweep) return u.deep_.finds().empty() ? @"Signals are gone to once the sweep is done" : @"Looking for new signals";
    return u.log_.writing() >= 0 ? @"Recording" : u.deep_stop_.what == What::Spot ? @"Waiting for short bursts" : u.deep_stop_.what == What::Listen ? @"Anything new here?" : u.deep_look_.signal ? @"What is this?" : @"Listening";
}
- (NSString*)deepNowFreq {
    Ui& u = self.ui;
    return !u.deep_on() ? @"" : u.deep_stop_.what == What::Sweep ? str(fmt("%.0f MHz", u.snap_.scan_at / 1e6)) : str(mhz(u.set_.freq) + " MHz");
}
- (float)deepSweep {
    Ui& u = self.ui;
    if (!u.deep_on() || u.deep_stop_.what != What::Sweep) return -1;
    return static_cast<float>(std::clamp((u.snap_.scan_at - u.snap_.scan_lo) / std::max(1., u.snap_.scan_hi - u.snap_.scan_lo), 0., 1.));
}
- (NSString*)deepFound {
    Ui& u = self.ui;
    return str(counted(u.deep_.finds().size(), "signal", "signals") + ", " + std::to_string(u.deep_.known()) + " recognised");
}
- (NSInteger)deepLogged { return self.ui.deep_save_ == Ui::DeepKeep::Nothing ? -1 : self.ui.deep_kept_all(); }
- (NSString*)deepAge {
    const DeepScan& d = self.ui.deep_;
    return d.running() ? @"so far" : str((d.seconds() < 60 ? std::to_string(d.seconds()) + " s, " : time_name(d.seconds() / 60) + ", ") + ago(unix_now() - d.when()));
}
- (NSArray<SDRTab*>*)deepKinds {
    NSMutableArray* out = [NSMutableArray array];
    for (const auto& [label, n] : self.ui.deep_.labels()) {
        SDRTab* t = [SDRTab new];
        t.name = str(label), t.count = n, t.rgb = label_ink(label);
        [out addObject:t];
    }
    return out;
}
- (NSArray<SDRTab*>*)deepTabs {
    NSMutableArray* out = [NSMutableArray array];
    for (const Ui::DeepTab& d : self.ui.deep_tabs()) {
        SDRTab* t = [SDRTab new];
        t.name = d.what == Ui::DeepTab::All ? @"All" : d.what == Ui::DeepTab::Kept ? @"In the log" : str(d.label);
        t.count = d.count;
        t.rgb = d.what == Ui::DeepTab::All ? kAmber : d.what == Ui::DeepTab::Kept ? kRose : label_ink(d.label);
        [out addObject:t];
    }
    return out;
}
- (NSInteger)deepTab { return self.ui.deep_tab_; }
- (void)setDeepTab:(NSInteger)i { self.ui.deep_tab_ = static_cast<int>(i), self.ui.deep_row_ = 0, self.ui.dirty_ = true; }
- (NSInteger)pickedDeep { return self.ui.deep_page_ == DeepPage::Where ? self.ui.deep_where_row_ : self.ui.deep_row_; }
- (void)setPickedDeep:(NSInteger)i { (self.ui.deep_page_ == DeepPage::Where ? self.ui.deep_where_row_ : self.ui.deep_row_) = static_cast<int>(i), self.ui.dirty_ = true; }
- (NSArray<SDRRow*>*)deepRows {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    if (u.deep_page_ == DeepPage::Where) {
        NSInteger at = 0;
        if (u.deep_bookmarks_) {
            for (const ScanChoice& w : u.scan_choices()) {
                SDRRow* o = choice_row(u, at++, w);
                o.ticked = w == deep_or_all(u);
                [out addObject:o];
            }
            return out;
        }
        const auto& off = u.set_.deep_off;
        auto add = [&](const std::string& name, const std::string& tail, bool on) {
            SDRRow* o = row(at++, name, "", tail);
            o.ticked = on;
            [out addObject:o];
        };
        auto in = [&](const std::string& name) { return std::find(off.begin(), off.end(), name) == off.end(); };
        add("All bands", "all or none", off.empty());
        for (const Band& b : bands()) add(b.name, std::to_string(std::lround(b.lo / 1e6)) + " to " + std::to_string(std::lround(b.hi / 1e6)) + " MHz", in(b.name));
        add(kBetween, "what has no band here", in(kBetween));
        return out;
    }
    const std::vector<Ui::Kept>& kept = u.deep_kept();
    const std::vector<int> rows = u.deep_rows();
    for (size_t i = 0; i < rows.size(); ++i) {
        const DeepFind& f = u.deep_.finds()[static_cast<size_t>(rows[i])];
        const Ui::Kept& in = kept[static_cast<size_t>(rows[i])];
        const int mark = u.store_.find_bookmark(f.freq, 2e3);
        const bool saved = mark >= 0 && !u.deep_.from_channels(), skipped = u.deep_skipped(f.freq);
        const std::string name = mark >= 0 ? u.store_.bookmarks[static_cast<size_t>(mark)].name : f.name;
        // draw_deep says this about the picked one only; here there is room for all.
        std::string about = f.detail.empty() ? band_at(f.freq).name : f.detail;
        if (f.known() && mark >= 0 && f.name != name) about = f.name + ", " + about;
        if (!f.heard && f.visits && !f.wide) about = u.deep_.from_channels() ? "Silent each time it was gone to" : "Seen by the sweep, but silent each time it was gone to";
        if (in.any()) about = (in.clips ? counted(static_cast<size_t>(in.clips), "recording", "recordings") : "") + (in.clips && in.messages ? ", " : "") + (in.messages ? counted(static_cast<size_t>(in.messages), "message", "messages") : "");
        SDRRow* o = row(static_cast<NSInteger>(i), name, about, "", label_ink(f.label));
        o.freq = f.freq;
        o.freqText = str(fmt(f.wide ? "%.0f" : "%.4f", f.freq / 1e6));
        o.kind = str(f.label);
        o.tail = str(skipped ? "skipped" : in.any() ? std::to_string(in.clips + in.messages) + " kept" : saved ? "saved" : f.sure >= 90 ? "certain" : f.sure >= 60 ? "likely" : f.heard ? "not sure" : f.visits ? "was gone" : "not gone to");
        o.tailInk = skipped ? SDRInkDim : in.any() ? SDRInkRose : saved ? SDRInkSky : f.sure >= 90 ? SDRInkMint : SDRInkDim;
        o.faint = !f.known();
        o.muted = skipped;
        [out addObject:o];
    }
    return out;
}
- (BOOL)deepPickedKept {
    Ui& u = self.ui;
    const std::vector<int> rows = u.deep_rows();
    const size_t at = static_cast<size_t>(u.deep_row_);
    return u.deep_page_ == DeepPage::Results && at < rows.size() && u.deep_kept()[static_cast<size_t>(rows[at])].any();
}
- (NSString*)deepAbout { return self.ui.deep_.running() ? @"Signals are listed as they are found." : @"Try a longer time, or put the antenna up higher and away from the computer."; }

// ---- the last hours: draw_past

- (BOOL)pastEmpty { return self.ui.past_.lines().size() < 3; }
- (double)pastMiddle { return self.ui.snap_.centre > 0 ? self.ui.snap_.centre : self.ui.set_.freq; }
- (double)pastLow { return self.pastMiddle - Source::kRate / 2; }
- (double)pastHigh { return self.pastMiddle + Source::kRate / 2; }
- (double)pastFreq { return self.ui.past_freq_; }
- (long)pastTop { return self.ui.past_top(); }
- (long)pastSpan { return static_cast<long>(kPastScales[self.ui.past_scale_]) * kPastRows; }
- (long)pastAt { return self.pastTop - 1 - static_cast<long>(self.ui.past_row_) * kPastScales[self.ui.past_scale_]; }
- (long)pastFirst { return self.ui.past_.lines().empty() ? 0 : self.ui.past_.lines().front().when; }
- (NSInteger)pastScale { return self.ui.past_scale_; }
- (void)setPastScale:(NSInteger)s {  // as W and E: the moment under the cross stays where it is
    Ui& u = self.ui;
    const long at = self.pastAt;
    u.past_scale_ = static_cast<int>(std::clamp<NSInteger>(s, 0, 4));
    u.past_end_ = at + static_cast<long>(u.past_row_) * kPastScales[u.past_scale_];
    if (u.past_end_ >= unix_now()) u.past_end_ = 0;
    u.dirty_ = true;
}
- (NSArray<NSString*>*)pastScales {
    NSMutableArray* a = [NSMutableArray array];
    for (const char* n : kPastNames) [a addObject:@(n)];
    return a;
}
- (NSString*)pastText { return str(mhz(self.ui.past_freq_) + " MHz"); }
- (NSString*)pastName {
    Ui& u = self.ui;
    const History::Use use = u.past_.use(u.past_freq_, 10e3, self.pastTop - self.pastSpan, self.pastTop);
    const int share = std::max(1, use.busy * 100 / std::max(1, use.lines));
    const std::string name = u.place_name(u.past_freq_);
    if (!use.busy) return str(name + ". Nothing here in this time.");
    return str(name + (share >= 95 ? ". On all the time." : ". On " + std::to_string(share) + "% of this time, " + (use.times == 1 ? "once." : std::to_string(use.times) + " times.")));
}
- (NSString*)pastState {
    Ui& u = self.ui;
    const long step = kPastScales[u.past_scale_], at = self.pastAt;
    std::vector<int> v;
    u.past_.row(at / step * step, (at / step + 1) * step, u.past_freq_ - 5e3, u.past_freq_ + 5e3, 1, v);
    return str(clock_text(at / step * step, step < 60 ? "%H:%M:%S" : "%H:%M", "%d %b %H:%M") + (v[0] < 0 ? ", not received" : v[0] < 24 ? ", quiet" : fmt(", %.0f dB", v[0] / 2.)));
}
- (CGImageRef)copyPast {
    Ui& u = self.ui;
    // A row for as little as it was kept for, where the original has room for a hundred.
    const long span = self.pastSpan, step = std::max<long>(History::kStep, span / 400), top = self.pastTop;
    const int rows = static_cast<int>(span / step), wide = static_cast<int>(Source::kRate / 5000);
    std::vector<uint8_t> rgb;
    rgb.reserve(static_cast<size_t>(rows * wide * 3));
    std::vector<int> v;
    for (int y = 0; y < rows; ++y) {
        u.past_.row(top - (y + 1) * step, top - y * step, self.pastLow, self.pastHigh, wide, v);
        for (int m : v) {
            const Rgb c = m < 0 ? kPanel : heat_ink(u.set_.palette, (static_cast<float>(m) / 2 - 9) / 34);
            rgb.push_back(static_cast<uint8_t>(c >> 16)), rgb.push_back(static_cast<uint8_t>(c >> 8)), rgb.push_back(static_cast<uint8_t>(c));
        }
    }
    return image(rgb, wide, rows);
}
- (void)pastPick:(double)freq at:(long)when {
    Ui& u = self.ui;
    const double raster = std::max(band_at(freq).raster, 5e3);
    u.past_freq_ = std::clamp(std::round(freq / raster) * raster, self.pastLow + 5e3, self.pastHigh - 5e3);
    u.past_row_ = static_cast<int>(std::clamp<long>((self.pastTop - 1 - when) / kPastScales[u.past_scale_], 0, kPastRows - 1));
    u.dirty_ = true;
}
- (void)pastMove:(long)seconds {
    Ui& u = self.ui;
    const long now = unix_now(), first = self.pastFirst + self.pastSpan / 2;
    const long end = std::max((u.past_end_ ? u.past_end_ : now) - seconds, std::min(first, now));
    u.past_end_ = end >= now ? 0 : end;
    u.dirty_ = true;
}

// ---- busy times: draw_stats

- (NSInteger)statsPage { return self.ui.stats_page_; }
- (void)setStatsPage:(NSInteger)i { self.ui.stats_page_ = static_cast<int>(i), self.ui.stats_row_ = 0, self.ui.dirty_ = true; }
- (NSInteger)pickedStat { return self.ui.stats_row_; }
- (void)setPickedStat:(NSInteger)i { self.ui.stats_row_ = static_cast<int>(i), self.ui.dirty_ = true; }
- (NSArray<SDRRow*>*)stats {
    Ui& u = self.ui;
    if (millis() - u.stats_at_ > 5000) u.stats_ = make_stats(u.store_.activity, u.messages_.all(), u.clips_), u.stats_at_ = millis();
    NSMutableArray* out = [NSMutableArray array];
    NSInteger at = 0;
    if (u.stats_page_ == 0)
        for (const Stats::Channel& s : u.stats_.channels) {
            SDRRow* o = row(at++, u.place_name(s.freq), s.always() ? "never stops" : s.best_hour >= 0 ? "busiest at " + fmt("%02.0f:00", s.best_hour) : counted(static_cast<size_t>(s.looks), "look", "looks"), fmt("%.0f%%", s.share() * 100), s.always() ? kDim : kMint);
            put_freq(o, s.freq);
            o.share = s.share();
            [out addObject:o];
        }
    if (u.stats_page_ == 2)
        for (const Stats::Talker& s : u.stats_.talkers) {
            SDRRow* o = row(at++, s.name, ago(unix_now() - s.last), counted(static_cast<size_t>(s.calls), "call", "calls"), s.kind == "DMR" ? kViolet : s.kind == "TETRA" ? kCoral : kTeal);
            put_freq(o, s.freq);
            o.kind = str(s.kind);
            o.share = static_cast<float>(s.calls) / static_cast<float>(std::max(1, u.stats_.talkers[0].calls));
            [out addObject:o];
        }
    return out;
}
- (NSArray<NSNumber*>*)statsLooks {
    NSMutableArray* a = [NSMutableArray array];
    for (int n : self.ui.stats_.looks) [a addObject:@(n)];
    return a;
}
- (NSArray<NSNumber*>*)statsHours {
    NSMutableArray* a = [NSMutableArray array];
    for (float n : self.ui.stats_.hours) [a addObject:@(n)];
    return a;
}
- (NSInteger)statsBest {
    const Stats& s = self.ui.stats_;
    float top = 0.05f;
    int best = -1;
    for (int h = 0; h < 24; ++h)
        if (s.looks[h] >= 3 && s.hours[h] > top) top = s.hours[h], best = h;
    return best;
}
- (NSString*)statsText {
    Ui& u = self.ui;
    const NSInteger best = self.statsBest;
    int all = 0;
    for (int n : u.stats_.looks) all += n;
    switch (u.stats_page_) {
        case 1:
            if (!all) return @"Discover's sweeps, the bookmark scan and listening fill this in as they go: how much is on the air at each hour of the day.";
            if (best < 0) return @"Quiet at every hour looked at so far.";
            return str("Most is going on around " + fmt("%02.0f:00", static_cast<double>(best)) + ": a channel is then on the air " + fmt("%.0f%%", u.stats_.hours[best] * 100) + " of the time. Stations that never stop are left out.");
        case 2: return @"Digital radios (DMR, TETRA, NXDN and dPMR) send their number with each call. Those heard are counted here. With the log on they are kept after the app closes.";
        default: return @"Discover's sweeps, the bookmark scan and listening count how often each channel is on the air. Let one of them run for a while.";
    }
}

// ---- places: draw_places

- (NSArray<SDRRow*>*)places {
    Ui& u = self.ui;
    NSMutableArray* out = [NSMutableArray array];
    const auto& all = u.store_.sites();
    const Site& me = u.store_.here();
    for (size_t i = 0; i < all.size(); ++i) {
        const Site& s = all[i];
        const bool here = s.id == me.id;
        const int n = here ? static_cast<int>(u.store_.bookmarks.size()) : i < u.place_saved_.size() ? u.place_saved_[i] : 0;
        std::string sub = n ? counted(static_cast<size_t>(n), "bookmark", "bookmarks") : "No bookmarks";
        if (!s.placed()) sub += ", no spot on the map";
        else if (!s.town.empty() && s.town != s.name) sub += ", near " + s.town;
        SDRRow* o = row(static_cast<NSInteger>(i), s.name, sub, !here && s.placed() && me.placed() ? far(km_between({s.lat, s.lon}, {me.lat, me.lon})) + " away" : "", here ? kMint : s.placed() ? kDim : kLine);
        o.here = here;
        [out addObject:o];
    }
    return out;
}
- (NSInteger)pickedPlace { return self.ui.place_row_; }
- (void)setPickedPlace:(NSInteger)i { self.ui.place_row_ = static_cast<int>(i), self.ui.delete_until_ = 0, self.ui.dirty_ = true; }
@end
