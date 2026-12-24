// The picture for a large screen: the whole window at 37 Hz a step, some 70 times a second, on a
// thread of its own. The engine's own, coarser spectrum goes on doing the measuring, so what the
// app finds and says stays the same as on the Cardputer.
#pragma once
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

#include "engine.h"

class DisplayTap final : public SpectrumTap {
public:
    static constexpr int kBins = 65536, kRows = 1024;
    static constexpr float kNothing = -999;

    DisplayTap();
    ~DisplayTap() override;
    void feed(const cf* x, size_t n, double centre) override;

    // The level over the noise floor in dB at each of `count` columns from lo to hi, or kNothing outside
    // the window. peaks may be null. False when there is nothing yet.
    bool trace(double lo, double hi, int count, float* level, float* peaks) const;
    void reset_peaks();

    // The waterfall, for the graphics chip to read where it lies: kRows rows of kBins levels in half
    // dB, 20 at the floor, in a ring. centres: the middle of each row in Hz, 0 for an empty one.
    const uint8_t* rows() const { return rows_; }
    static constexpr size_t rows_bytes() { return static_cast<size_t>(kBins) * kRows; }
    const double* centres() const { return centres_; }
    uint64_t written() const { return written_; }  // rows so far; the newest is at (written - 1) % kRows
    float ms() const { return ms_; }               // what one picture takes, for the tests

private:
    void loop();
    void picture(double centre);
    void flatten(double centre);
    std::vector<float> coarse_;
    double coarse_centre_{0};
    struct Impl;
    std::unique_ptr<Impl> fft_;

    std::mutex in_;
    std::condition_variable cv_;
    std::vector<cf> ring_;
    size_t head_{0}, filled_{0};
    double centre_{0};
    bool fresh_{false}, quit_{false};

    std::vector<cf> work_;
    std::vector<float> power_, row_power_, db_, before_;
    double row_centre_{0};
    int row_count_{0};
    float floor_{-100};
    bool floor_known_{false};

    mutable std::mutex out_;
    std::vector<float> shown_, peak_;
    double shown_centre_{0};

    uint8_t* rows_{nullptr};
    double centres_[kRows]{};
    std::atomic<uint64_t> written_{0};
    std::atomic<float> ms_{0};
    std::thread thread_;
};
