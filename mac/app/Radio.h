// The radio, as the Swift side sees it. Everything here is for the main thread only.
//
// Behind it are the original program's engine and its interface logic (src/ui.cpp): what each key
// does, the scan, the watch, the corrections and so on are the original's. The Mac side only draws,
// and turns clicks into the same actions the keys take.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// In the order of Ui::View. Anything past the last one is a screen this app has no drawing of yet.
typedef NS_ENUM(NSInteger, SDRView) {
    SDRViewExplore, SDRViewDiscover, SDRViewBands, SDRViewSaved, SDRViewOptions, SDRViewHelp, SDRViewData, SDRViewAbout, SDRViewHunt, SDRViewSky, SDRViewLog,
    SDRViewLearn, SDRViewMap, SDRViewWelcome, SDRViewScan, SDRViewAlerts, SDRViewPlaces, SDRViewPast, SDRViewStats, SDRViewLists, SDRViewDeep, SDRViewFriends, SDRViewUnknown
};
// In the order of Ui::Entry.
typedef NS_ENUM(NSInteger, SDREntry) {
    SDREntryNone, SDREntryFrequency, SDREntryName, SDREntryPair, SDREntryTown, SDREntryWho, SDREntryWhoName, SDREntryLabels, SDREntryLabelName, SDREntryListName,
    SDREntryPlaceName, SDREntryPlaceCopy, SDREntryPlaceFar
};
typedef NS_ENUM(NSInteger, SDRKey) { SDRKeyUp = 1, SDRKeyDown, SDRKeyLeft, SDRKeyRight, SDRKeyEnter, SDRKeyEsc, SDRKeyBackspace, SDRKeyTab, SDRKeyChar };
typedef NS_ENUM(NSInteger, SDRInk) { SDRInkText, SDRInkDim, SDRInkAmber, SDRInkRose, SDRInkMint, SDRInkSky, SDRInkViolet, SDRInkCoral, SDRInkTeal };

@interface SDRChip : NSObject
@property NSString *text;
@property SDRInk ink;
@property BOOL filled;
@end

@interface SDRTab : NSObject  // one of a row of lists to choose from
@property NSString *name;
@property NSInteger count;  // -1 to say nothing
@property uint32_t rgb;     // its colour, 0xRRGGBB
@end

@interface SDRBanner : NSObject  // an alert: somebody or something wanted is on the air
@property NSString *who, *text, *freqText, *keys;
@end

@interface SDRFact : NSObject
@property NSString *title, *text;
@end

@interface SDRHit : NSObject
@property NSInteger ident;
@property double freq;
@property NSString *freqText, *label, *width, *tag, *share;
@property float snr;
@property BOOL isNew, isVoice, live, sitting;  // sitting: the watch is on it now
@end

@interface SDRBand : NSObject
@property NSInteger row;  // 0 is the whole range
@property NSString *name, *group, *range, *note, *teach, *mode, *channels, *width, *span, *pairs, *worth;
@property double lo, hi;
@property BOOL reachable;
@end

@interface SDRSaved : NSObject
@property NSInteger row;  // in the list shown
@property double freq;
@property NSString *freqText, *name, *detail, *labels;
@property uint32_t labelRgb;
@property BOOL priority, skipped, sitting, talking, alert;
@end

@interface SDRMessage : NSObject
@property NSInteger row;  // in the list shown
@property NSString *from, *kind, *text, *when, *freqText, *state;
@property BOOL hasPicture, saved;
@property float progress, aspect;  // of the picture
@end

@interface SDRClip : NSObject
@property NSInteger row;  // in the list shown
@property NSInteger ident;
@property NSString *when, *freqText, *who, *extra, *length;
@property NSData *shape;  // floats 0..1, its loudness along its length
@property BOOL heard, playing;
@end

@interface SDRGroup : NSObject  // one frequency in the log
@property NSInteger row;
@property double freq;
@property NSString *freqText, *name, *counts, *kind;
@property SDRInk ink;
@property NSArray<NSNumber *> *hours;  // 24
@end

@interface SDROption : NSObject
@property NSInteger row;
@property NSString *name, *note, *value;
@property BOOL isAction;
@end

@interface SDRMark : NSObject  // on the spectrum
@property double freq;
@property NSString *name;
@property BOOL bookmark;
@end

@interface SDRIdentity : NSObject
@property BOOL listening, nothing;  // still measuring; measured, and nothing there
@property NSString *title, *sure, *openness, *why, *about, *footnote;
@property BOOL likely, encrypted;
@property NSArray<SDRFact *> *facts;
@property NSString *mode;
@end

@interface SDRBusy : NSObject
@property NSString *freqText, *name, *summary;
@property NSInteger hour;
@property NSArray<NSNumber *> *looks, *share;  // 24 each
@end

// A row of any of the newer lists. What a screen has no use for stays empty.
@interface SDRRow : NSObject
@property NSInteger row;  // in the list shown
@property double freq;
@property NSString *freqText, *name, *note, *tail, *kind;
@property uint32_t rgb;       // of its mark, 0xRRGGBB, 0 for none
@property SDRInk tailInk;
@property NSInteger ticked;   // -1 where there is nothing to tick
@property BOOL here, bell, muted, faint;
@property float share;        // 0 to 1 as a bar, below 0 for none
@end

typedef NS_ENUM(NSInteger, SDRSymbol) { SDRSymbolDot, SDRSymbolHome, SDRSymbolAircraft, SDRSymbolShip, SDRSymbolBalloon, SDRSymbolLanding, SDRSymbolSource };

@interface SDRStation : NSObject  // on the map
@property NSString *ident, *name, *note, *tail;
@property uint32_t rgb;
@property SDRSymbol symbol;
@property double lat, lon, course;
@property BOOL placed, live, fresh, picked;
@property NSData *track;  // doubles, latitude and longitude in turn
@end

@interface SDRShape : NSObject  // drawn over the map: where a direction points, the likely area, a reading
@property NSData *points;       // doubles, latitude and longitude in turn. One point alone is a spot
@property uint32_t rgb;
@property float fill, line;     // how strong the inside is, how wide the edge
@property NSString *text;
@end

@interface SDRRadio : NSObject
- (instancetype)initWithFolder:(NSString *)folder simulated:(BOOL)simulated sound:(BOOL)sound callsigns:(nullable NSString *)callsigns;
- (BOOL)tick;  // moves everything on; true when something worth drawing has changed
- (void)finish;
@property(readonly) BOOL wantsToQuit, keepAwake;
@property(readonly) BOOL keepScreenOn;  // Options: "Screen, no key pressed"
- (void)behind:(BOOL)on;                 // the display sleeps or the Mac is locked

// ---- keys, exactly as on the original
- (void)press:(SDRKey)key character:(unichar)ch repeated:(BOOL)repeated held:(NSInteger)ms;
- (void)releaseKey:(SDRKey)key held:(NSInteger)ms;
- (void)type:(NSString *)ch;  // one character
@property(readonly) float quitHold;

// ---- where we are
@property SDRView view;
@property(readonly) NSInteger rawView;
@property(readonly) SDREntry entry;
@property(readonly) NSString *entryTitle, *entryText, *entryNote, *entryHint;
@property(readonly, nullable) NSString *toast;
// The original has something over the screen that this app doesn't draw: the keys behind Tab. copyOriginal shows it, and the keys work on it as on the original.
@property(readonly) BOOL covered;
@property(readonly, nullable) SDRBanner *banner;
- (void)closeBanner;
@property(readonly) NSString *place;  // where the person listens from
@property(readonly) BOOL logging;     // the log keeps something somewhere
@property(readonly) BOOL deepRunning;
@property(readonly) float deepProgress;
@property(readonly) BOOL connected, calibrating, seeking, scanning;
@property(readonly) NSString *status, *device, *folder;
@property(readonly) NSInteger unheard, lost;
@property(readonly) NSInteger callsigns;  // how many DMR radios the list names
- (BOOL)useCallsigns:(NSString *)file;     // RadioID.net's user.csv; keeps it in the folder. Any thread
@property(readonly) double reachLow, reachHigh, seekingAt;

// ---- listening
@property(readonly) double freq, step;
@property(readonly) NSString *station, *info, *stepText, *widthText, *bandNote;
@property NSInteger mode, width, squelch, volume, cleaner, palette;
@property(readonly) NSArray<NSString *> *modes, *widths, *squelches, *cleaners, *palettes, *steps;
@property NSInteger stepIndex;
@property BOOL muted, peaks;
@property(readonly) BOOL recording, open;
@property(readonly) float snr;
@property(readonly) NSArray<SDRChip *> *chips;
@property(readonly) SDRChip *kind;            // what the listening screen is for: FM, VOICE, DMR, TETRA...
@property(readonly) BOOL waterfallOnly;       // Y: the spectrum instead of the listening screen
- (void)toggleWaterfall;
@property(readonly) NSArray<SDRMark *> *marks;
@property(readonly) double passLow, passHigh;  // the slice being heard
@property(readonly) double span;               // what W and E zoom to
- (void)tune:(double)hz;            // follows the band, as typing it does
- (void)tuneNear:(double)hz reach:(double)reach;  // a click: takes the signal or channel closest by
- (void)stepBy:(NSInteger)direction;
- (void)seek:(NSInteger)direction;
- (void)record;
- (void)bookmark;

// ---- the picture
- (BOOL)traceFrom:(double)lo to:(double)hi count:(NSInteger)count level:(float *)level peaks:(nullable float *)peaks;
@property(readonly, class) float nothing;  // a level outside the window
@property(readonly) double windowCentre, windowWidth;
@property(readonly) const uint8_t *waterfall;
@property(readonly) NSInteger waterfallBins, waterfallRows;
@property(readonly) const double *waterfallCentres;
@property(readonly) uint64_t waterfallWritten;
@property(readonly) NSData *paletteStops;  // 6 x RGB, floats

// ---- dual watch
@property(readonly) BOOL dual;
@property(readonly) double dualFreq;
@property(readonly) NSInteger focus;
@property(readonly) NSString *dualState;
- (void)toggleDual;
- (void)focusOn:(NSInteger)half;
- (void)nextPair;
- (NSString *)paneTitle:(NSInteger)half;
- (NSString *)paneState:(NSInteger)half;
- (NSData *)paneSpectrum:(NSInteger)half;  // floats, dB over the floor, 240 kHz across
- (double)paneWidth:(NSInteger)half;       // Hz being heard

// ---- identify
@property(readonly, nullable) SDRIdentity *identity;
@property(readonly) NSArray<SDRFact *> *channelFacts;  // what a digital channel says about itself
- (void)identify;
- (void)closeIdentify;
- (void)acceptIdentity;

// ---- discover
@property(readonly) NSString *sweepTitle, *sweepState, *sweepNote, *sweepEmpty, *sortName;
@property(readonly) double sweepLow, sweepHigh, sweepAt;
@property(readonly) NSData *panorama, *panoramaPeak;  // floats, dB
@property(readonly) NSArray<SDRHit *> *hits;
@property(readonly) BOOL watchingHits;
@property NSInteger pickedHit;
- (void)sweepBand:(NSInteger)row;  // 0 is the whole range
@property(readonly) NSInteger sweepRow;

// ---- bands
@property(readonly) NSArray<SDRBand *> *bands;
@property NSInteger pickedBand;

// ---- bookmarks, by label, and history
@property(readonly) NSArray<SDRTab *> *savedTabs;  // All, each label, No label, History
@property NSInteger savedTab;
@property(readonly) BOOL history;                  // the tab open is History
@property(readonly) NSArray<SDRSaved *> *saved;
@property NSInteger pickedSaved;
@property(readonly) NSString *savedEmpty;
@property(readonly) BOOL scanningBookmarks, labelOpen;
@property(readonly, nullable) SDRBusy *busy;
- (void)closeBusy;

// ---- the log: recordings and messages, by frequency
@property(readonly) BOOL logHere;             // one frequency, rather than every one
@property(readonly) NSString *logFreqText, *logState;
@property(readonly) BOOL logOn, logWriting;   // here, or anywhere when every frequency is shown
@property(readonly) NSArray<NSString *> *logTabs;
@property NSInteger logTab;                   // Here: recordings, messages. Every: by frequency, recordings, messages
@property(readonly) NSInteger logList;        // 0 recordings, 1 messages, 2 by frequency
@property(readonly) NSArray<SDRClip *> *clips;
@property(readonly) NSArray<SDRMessage *> *messages;
@property(readonly) NSArray<SDRGroup *> *groups;
@property(readonly) NSString *clipsSize;
@property NSInteger pickedRow;                // in whichever list is shown
@property(readonly) NSInteger playingClip;
@property(readonly) float playProgress;
@property(readonly) NSInteger unread;
- (void)logEverywhere;                        // A: this frequency, or all of them
- (nullable CGImageRef)copyPicture:(NSInteger)row CF_RETURNS_RETAINED;

// ---- options and help
@property(readonly) NSArray<SDROption *> *options;
@property(readonly) NSInteger pickedOption;
- (void)change:(NSInteger)row by:(NSInteger)direction;
@property(readonly) NSArray<NSString *> *helpTitles;
- (NSArray<SDRFact *> *)helpPage:(NSInteger)page;

// ---- the data itself
@property(readonly) NSData *wave;
@property(readonly) float symbolRate;
@property(readonly) NSInteger dataView;

// ---- finder
@property(readonly) float huntLevel, huntBest;
@property(readonly) NSArray<NSNumber *> *huntTrace;  // newest first
@property(readonly) BOOL huntBeeps, overloaded;

// ---- weather pictures
@property(readonly) NSString *skyTitle, *skyStatus;
@property(readonly) SDRInk skyInk;
@property(readonly) NSInteger skyLines;
- (nullable CGImageRef)copySkyPicture CF_RETURNS_RETAINED;

// ---- the receiver itself
@property(readonly) NSString *tuner;
@property(readonly) NSArray<NSNumber *> *gains;  // tenths of a dB
@property(readonly) NSInteger gainInUse;
- (void)setGain:(NSInteger)tenths automatic:(BOOL)automatic;
- (void)setBiasTee:(BOOL)on;
- (void)setDirectSampling:(BOOL)on;
@end

// The offline map at any size. It has its own hold on the map files, so it may draw on another thread.
@interface SDRMap : NSObject
@property(readonly) BOOL ready;
@property(atomic) NSInteger wanted;  // a drawing with another number gives up
- (nullable CGImageRef)copyLat:(double)lat lon:(double)lon per:(double)km width:(double)w height:(double)h scale:(double)scale number:(NSInteger)n CF_RETURNS_RETAINED;
@end

// The screens that came with the original's 0.13, in More.mm.
@interface SDRRadio (More)
// How the original draws the present view, or its listening screen without the lines of text above and below
// that this app has elsewhere. Drawn at `scale` pixels for each of its own.
- (nullable CGImageRef)copyOriginal:(double)scale CF_RETURNS_RETAINED;
- (nullable CGImageRef)copyListening:(double)scale CF_RETURNS_RETAINED;

// ---- things to choose from while typing
@property(readonly) NSArray<SDRRow *> *entryRows;  // towns and streets, labels, or the choices 1 and 2
@property NSInteger pickedEntryRow;
@property NSInteger whoKind;                       // talkgroup, radio, callsign

// ---- the map
@property(readonly) BOOL mapReady, mapEverywhere, mapHome;
@property(readonly) NSInteger mapPage;             // live, one station, where am I, turning, a source
@property(readonly) NSString *mapKey;              // changes when the map should show another part
@property(readonly) double mapZoom;                // the width W and E picked, 0 to fit
@property(readonly) double mapLat, mapLon, mapAcross, mapDown;  // what it should show, in km
@property(readonly) double homeLat, homeLon;
@property(readonly) NSArray<SDRStation *> *stations;
@property NSString *pickedStation;
@property(readonly) NSString *mapTitle, *mapText, *mapNote, *mapHint;
@property(readonly) SDRInk mapInk;
@property(readonly) NSArray<SDRFact *> *mapFacts;
@property(readonly) NSArray<SDRShape *> *mapShapes;
@property(readonly) BOOL mapPickedSource, whereNew, whereTurn, whereLevel, turnFound, turnDone, turnAny;
- (void)setWhereLat:(double)lat lon:(double)lon km:(double)km;
@property(readonly) float measuring;               // 0 to 1 while a strength is taken, below 0 otherwise
@property(readonly) NSArray<NSNumber *> *turnLevels;  // 8, 0 to 1, below 0 for those not taken
@property(readonly) NSInteger turnWay;
@property(readonly) double turnDegrees;

// ---- the scanner
@property(readonly) BOOL scanOn, scanLive, scanStopped, scanHeld, scanGroup;
@property(readonly) NSString *scanWhat, *scanState, *scanFreqText, *scanName, *scanWho, *scanTo, *scanCalls;
@property(readonly) NSArray<SDRRow *> *scanChannels, *scanStops;
- (void)listenTo:(SDRRow *)row;                    // tunes there and ends the scan

// ---- what to scan
@property(readonly) NSArray<SDRRow *> *lists;
@property NSInteger pickedList;
@property(readonly, nullable) NSString *listEdited;  // the list whose contents are open
@property(readonly) BOOL listOwn;                    // the one picked can be changed

// ---- alerts
@property NSInteger alertsTab;
@property(readonly) NSArray<SDRRow *> *alerts;
@property NSInteger pickedAlert;
@property(readonly) BOOL alertsRing, alertIsBookmark;
@property(readonly) NSString *alertsEmpty, *alertsNote;

// ---- deep scan
@property(readonly) BOOL deepOn, deepPaused;       // deepOn: it has the receiver
@property NSInteger deepPage;                      // set up, where, running, results
@property(readonly) NSArray<NSString *> *deepTimes, *deepKeeps;
@property NSInteger deepTime, deepKeep;
@property BOOL deepKnown, deepBookmarks;
@property(readonly) NSString *deepWhere, *deepLeft, *deepNow, *deepNowNote, *deepNowFreq, *deepFound, *deepTimeNote, *deepKnownNote, *deepKeepNote, *deepAge, *deepAbout;
@property(readonly) float deepSweep;               // of the sweep under way, below 0 when there is none
@property(readonly) NSInteger deepSkips, deepLogged;
- (void)deepForgetSkips;
@property(readonly) NSArray<SDRTab *> *deepKinds, *deepTabs;
@property NSInteger deepTab;
@property(readonly) NSArray<SDRRow *> *deepRows;   // bands or bookmarks to choose, or the results
@property NSInteger pickedDeep;
@property(readonly) BOOL deepPickedKept;

// ---- the last hours
@property(readonly) BOOL pastEmpty;
@property(readonly) double pastLow, pastHigh, pastFreq;
@property(readonly) long pastTop, pastSpan, pastAt, pastFirst;  // Unix time and seconds
@property NSInteger pastScale;
@property(readonly) NSArray<NSString *> *pastScales;
@property(readonly) NSString *pastText, *pastName, *pastState;
- (nullable CGImageRef)copyPast CF_RETURNS_RETAINED;
- (void)pastPick:(double)freq at:(long)when;
- (void)pastMove:(long)seconds;                    // back in time, or forward

// ---- busy times
@property NSInteger statsPage;                     // channels, hours, people
@property(readonly) NSArray<SDRRow *> *stats;
@property NSInteger pickedStat;
@property(readonly) NSArray<NSNumber *> *statsLooks, *statsHours;  // 24 each
@property(readonly) NSInteger statsBest;           // the busiest hour, -1 when there is none
@property(readonly) NSString *statsText;

// ---- places
@property(readonly) NSArray<SDRRow *> *places;
@property NSInteger pickedPlace;
@end

NS_ASSUME_NONNULL_END
