// Settings of the USB receiver that only matter on a computer. Safe from any thread; the radio
// thread takes them over before its next block.
#pragma once
#include <atomic>
#include <climits>
#include <mutex>
#include <string>
#include <vector>

struct RtlSettings {
    static constexpr int kAuto = INT_MIN;
    std::atomic<int> gain{kAuto};       // tenths of a dB
    std::atomic<bool> bias{false};      // power for an amplifier at the antenna, up the cable
    std::atomic<bool> direct{false};    // below 24 MHz, listen on the chip's second input (RTL-SDR Blog V3)
    std::atomic<int> serial{0};         // goes up with every change
};
extern RtlSettings rtl_settings;

struct RtlInfo {
    std::string tuner;
    std::vector<int> gains;  // tenths of a dB
    int gain{0};             // the one in use, when the app sets it
};
RtlInfo rtl_info();

// What a tuner can reach, in Hz. Named as in rtl-sdr.h; false for one nobody knows.
struct TunerRange {
    const char* name;
    double lo, hi;
};
bool tuner_range(int type, TunerRange& out);
