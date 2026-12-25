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
// In the order of Ui::Entry. Frequency, Name, Pair and the two names typed for labels and lists are drawn here;
// the others are drawn as the original does.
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
// The original has something over the screen that this app doesn't draw: the keys behind Tab, a picker, the
// deep scan's card. smallScreen shows it, and the keys work on it as on the original.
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
@property(readonly) NSData *smallScreen;  // 320 x 170 RGBA: how the original draws the present view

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
@property(readonly) NSData *listening;        // 320 x 170 RGBA: the original's listening screen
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

NS_ASSUME_NONNULL_END
