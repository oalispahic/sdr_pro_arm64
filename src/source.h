// Where the radio samples come from: the USB receiver, or a simulated one.
#pragma once
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

class Source {
public:
    static constexpr double kRate = 2400000.0;
    // What the receiver in use can reach. Set when one is opened: every tuner is different.
    static inline double kMin = 50e6, kMax = 948e6;
    // What any of them can reach, for reading saved files before a receiver is open.
    static constexpr double kLowest = 500e3, kHighest = 2200e6;
    virtual ~Source() = default;
    virtual bool tune(double hz) = 0;  // returns when the tuner has settled
    // One block of unsigned 8-bit I/Q pairs. timed_out means: no data, ask again.
    // Blocks recorded before the last tune are skipped. False when the device is gone.
    virtual bool read(std::vector<uint8_t>& iq, bool& timed_out) = 0;
    virtual std::string name() const = 0;
    uint64_t lost() const { return lost_; }

protected:
    uint64_t lost_{0};  // blocks the computer was too slow for
};

// Empty pointer with a plain-language reason when there is no usable receiver.
std::unique_ptr<Source> open_rtlsdr_source(std::string& error);
// ppm: how far the simulated crystal is off.
std::unique_ptr<Source> make_sim_source(bool realtime, float ppm = 0);
