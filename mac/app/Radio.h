// The radio, as the Swift side sees it. Everything here is for the main thread only.
//
// Behind it are the original program's engine and its interface logic (src/ui.cpp): what each key
// does, the scan, the watch, the corrections and so on are the original's. The Mac side only draws,
// and turns clicks into the same actions the keys take.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// In the order of Ui::View. Anything past the last one is a screen this app has no drawing of yet.
typedef NS_ENUM(NSInteger, SDRView) { SDRViewExplore, SDRViewDiscover, SDRViewBands, SDRViewSaved, SDRViewOptions, SDRViewHelp, SDRViewMessages, SDRViewData, SDRViewAbout, SDRViewHunt, SDRViewSky, SDRViewLog, SDRViewUnknown };
typedef NS_ENUM(NSInteger, SDREntry) { SDREntryNone, SDREntryFrequency, SDREntryName, SDREntryPair };
typedef NS_ENUM(NSInteger, SDRKey) { SDRKeyUp = 1, SDRKeyDown, SDRKeyLeft, SDRKeyRight, SDRKeyEnter, SDRKeyEsc, SDRKeyBackspace, SDRKeyTab, SDRKeyChar };
typedef NS_ENUM(NSInteger, SDRInk) { SDRInkText, SDRInkDim, SDRInkAmber, SDRInkRose, SDRInkMint, SDRInkSky };

@interface SDRChip : NSObject
@property NSString *text;
@property SDRInk ink;
@property BOOL filled;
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
@property NSInteger row;
@property double freq;
@property NSString *freqText, *name, *detail;
@property BOOL priority, skipped, sitting, talking;
@end

@interface SDRMessage : NSObject
@property NSInteger row;
@property NSString *from, *kind, *text, *when, *freqText;
@property BOOL hasPicture;
@property float progress, aspect;  // of the picture
@end

@interface SDRClip : NSObject
@property NSInteger ident;
@property NSString *when, *freqText, *who, *extra, *length;
@property BOOL heard, playing;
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

// ---- keys, exactly as on the original
- (void)press:(SDRKey)key character:(unichar)ch repeated:(BOOL)repeated held:(NSInteger)ms;
- (void)releaseKey:(SDRKey)key held:(NSInteger)ms;
- (void)type:(NSString *)ch;  // one character
@property(readonly) float quitHold;

// ---- where we are
@property SDRView view;
@property(readonly) NSInteger rawView;
@property(readonly) SDREntry entry;
@property(readonly) NSString *entryText, *entryNote;
@property(readonly, nullable) NSString *toast;
@property(readonly) BOOL connected, calibrating, seeking, scanning;
@property(readonly) NSString *status, *device, *folder;
@property(readonly) NSInteger unread, unheard, lost;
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
@property(readonly) NSString *sweepTitle, *sweepState, *sweepNote, *sortName;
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

// ---- bookmarks and history
@property BOOL history;
@property(readonly) NSArray<SDRSaved *> *saved;
@property NSInteger pickedSaved;
@property(readonly) BOOL scanningBookmarks;
@property(readonly, nullable) SDRBusy *busy;
- (void)closeBusy;

// ---- messages
@property(readonly) NSArray<SDRMessage *> *messages;
@property NSInteger pickedMessage;
- (nullable CGImageRef)copyPicture:(NSInteger)row CF_RETURNS_RETAINED;

// ---- transmission log
@property(readonly) NSArray<SDRClip *> *clips;
@property NSInteger pickedClip;
@property(readonly) NSInteger playingClip;
@property(readonly) float playProgress;
@property(readonly) BOOL logOn;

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
