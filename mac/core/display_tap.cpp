#include "display_tap.h"

#define Picture QuickdrawPicture  // an old Mac drawing type has the name of ours
#include <Accelerate/Accelerate.h>
#undef Picture
#include <algorithm>
#include <chrono>
#include <cmath>
#include <pthread.h>
#include <sys/mman.h>

struct DisplayTap::Impl {
    static constexpr int kLog = 16;
    FFTSetup setup = vDSP_create_fftsetup(kLog, kFFTRadix2);
    std::vector<float> window = std::vector<float>(kBins), re = std::vector<float>(kBins), im = std::vector<float>(kBins);
    Impl() { vDSP_hann_window(window.data(), kBins, vDSP_HANN_DENORM); }
    ~Impl() { vDSP_destroy_fftsetup(setup); }
};

DisplayTap::DisplayTap() : fft_(std::make_unique<Impl>()), ring_(kBins), work_(kBins), power_(kBins), row_power_(kBins), db_(kBins), shown_(kBins, -20.f), peak_(kBins, -20.f) {
    static_assert(1 << Impl::kLog == kBins);
    rows_ = static_cast<uint8_t*>(mmap(nullptr, rows_bytes(), PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0));
    if (rows_ == MAP_FAILED) throw std::bad_alloc();
    thread_ = std::thread([this] {
        pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
        loop();
    });
}

DisplayTap::~DisplayTap() {
    {
        std::lock_guard<std::mutex> g(in_);
        quit_ = true;
    }
    cv_.notify_all();
    thread_.join();
    munmap(rows_, rows_bytes());
}

void DisplayTap::feed(const cf* x, size_t n, double centre) {
    {
        std::lock_guard<std::mutex> g(in_);
        if (centre != centre_) centre_ = centre, filled_ = 0;
        if (n > static_cast<size_t>(kBins)) x += n - kBins, n = kBins;
        const size_t first = std::min(n, kBins - head_);
        std::copy_n(x, first, ring_.begin() + static_cast<long>(head_));
        std::copy_n(x + first, n - first, ring_.begin());
        head_ = (head_ + n) % kBins;
        filled_ = std::min<size_t>(kBins, filled_ + n);
        fresh_ = filled_ == static_cast<size_t>(kBins);
    }
    cv_.notify_one();
}

void DisplayTap::loop() {
    std::unique_lock<std::mutex> g(in_);
    for (;;) {
        cv_.wait(g, [this] { return fresh_ || quit_; });
        if (quit_) return;
        fresh_ = false;
        const size_t first = kBins - head_;
        std::copy_n(ring_.begin() + static_cast<long>(head_), first, work_.begin());
        std::copy_n(ring_.begin(), head_, work_.begin() + static_cast<long>(first));
        const double centre = centre_;
        g.unlock();
        const auto t = std::chrono::steady_clock::now();
        picture(centre);
        ms_ = std::chrono::duration<float, std::milli>(std::chrono::steady_clock::now() - t).count();
        g.lock();
    }
}

void DisplayTap::picture(double centre) {
    Impl& f = *fft_;
    DSPSplitComplex s{f.re.data(), f.im.data()};
    vDSP_ctoz(reinterpret_cast<const DSPComplex*>(work_.data()), 2, &s, 1, kBins);
    vDSP_vmul(s.realp, 1, f.window.data(), 1, s.realp, 1, kBins);
    vDSP_vmul(s.imagp, 1, f.window.data(), 1, s.imagp, 1, kBins);
    vDSP_fft_zip(f.setup, &s, 1, Impl::kLog, kFFTDirection_Forward);
    vDSP_zvmags(&s, 1, db_.data(), 1, kBins);
    // Power per Hz, lowest frequency first, on the same scale as the engine's.
    const float k = 1.f / (kBins * 0.375f * static_cast<float>(Source::kRate));
    vDSP_vsmul(db_.data() + kBins / 2, 1, &k, power_.data(), 1, kBins / 2);
    vDSP_vsmul(db_.data(), 1, &k, power_.data() + kBins / 2, 1, kBins / 2);
    flatten(centre);

    before_.clear();
    for (int i = kBins / 11; i < kBins - kBins / 11; i += 16) before_.push_back(power_[static_cast<size_t>(i)]);
    // The noise in a single look is spread out: its 30th percentile lies at 0.357 of the mean.
    const float floor = 10 * std::log10(percentile(before_, 0.3f) / 0.357f + 1e-20f);
    const bool moved = centre != shown_centre_;
    floor_ = !floor_known_ || moved ? floor : floor_ + 0.15f * (floor - floor_);
    floor_known_ = true;

    const float one = 1, tiny = 1e-20f, down = -floor_;
    auto level = [&](const std::vector<float>& p, std::vector<float>& out) {
        vDSP_vsadd(p.data(), 1, &tiny, out.data(), 1, kBins);
        vDSP_vdbcon(out.data(), 1, &one, out.data(), 1, kBins, 0);
        vDSP_vsadd(out.data(), 1, &down, out.data(), 1, kBins);
    };

    // Two looks to a row of the waterfall.
    if (row_centre_ != centre) row_centre_ = centre, row_count_ = 0;
    if (row_count_ == 0) row_power_ = power_;
    else vDSP_vadd(row_power_.data(), 1, power_.data(), 1, row_power_.data(), 1, kBins);
    if (++row_count_ == 2) {
        row_count_ = 0;
        const float half = 0.5f;
        vDSP_vsmul(row_power_.data(), 1, &half, row_power_.data(), 1, kBins);
        level(row_power_, db_);
        const float two = 2, twenty = 20, lo = 0, hi = 255;
        vDSP_vsmsa(db_.data(), 1, &two, &twenty, db_.data(), 1, kBins);
        vDSP_vclip(db_.data(), 1, &lo, &hi, db_.data(), 1, kBins);
        const uint64_t at = written_ % kRows;
        vDSP_vfixu8(db_.data(), 1, rows_ + at * kBins, 1, kBins);
        centres_[at] = centre;
        ++written_;
    }

    level(power_, db_);
    std::lock_guard<std::mutex> g(out_);
    if (moved) {
        shown_ = db_;
        std::fill(peak_.begin(), peak_.end(), -20.f);
        shown_centre_ = centre;
        return;
    }
    // Quick to rise and slower to fall, so short signals can be seen.
    for (size_t i = 0; i < static_cast<size_t>(kBins); ++i) shown_[i] += (db_[i] - shown_[i]) * (db_[i] > shown_[i] ? 0.35f : 0.12f);
    vDSP_vmax(shown_.data(), 1, peak_.data(), 1, peak_.data(), 1, kBins);
}

// The hump around the middle that a tuner without an intermediate frequency makes, taken off as
// flatten_centre in analysis.cpp does. That one is made for coarse, averaged spectra; a single fine
// look is too restless to measure it on, so here it is measured on a slow average.
void DisplayTap::flatten(double centre) {
    constexpr int kStep = 64, kCoarse = kBins / kStep, mid = kCoarse / 2;
    const bool fresh = coarse_.empty() || coarse_centre_ != centre;
    coarse_.resize(kCoarse);
    coarse_centre_ = centre;
    for (int i = 0; i < kCoarse; ++i) {
        float mean;
        vDSP_meanv(power_.data() + i * kStep, 1, &mean, kStep);
        coarse_[static_cast<size_t>(i)] += (mean - coarse_[static_cast<size_t>(i)]) * (fresh ? 1.f : 0.05f);
    }
    const double bin = Source::kRate / kCoarse;
    const float floor = percentile({coarse_.begin() + kCoarse / 11, coarse_.end() - kCoarse / 11}, 0.3f);
    std::vector<float> k;
    for (int i = 3; i * bin < 45e3; ++i) k.push_back((std::min(coarse_[static_cast<size_t>(mid + i)], coarse_[static_cast<size_t>(mid - i)]) - floor * 1.1f) * static_cast<float>(i));
    const float pile = std::max(0.f, percentile(k, 0.5f));
    if (floor > 0 && pile > 0 && pile * bin < floor * 130e3)  // much more is a real signal
        for (int i = 1; i * bin / kStep < 250e3; ++i) {
            const float share = 1 / (1 + pile / floor / std::max(1.f, static_cast<float>(i) / kStep));
            power_[static_cast<size_t>(kBins / 2 - i)] *= share, power_[static_cast<size_t>(kBins / 2 + i)] *= share;
        }
    // The receiver's own line at 0 Hz.
    const float beside = 0.25f * (power_[kBins / 2 - 4] + power_[kBins / 2 - 5] + power_[kBins / 2 + 4] + power_[kBins / 2 + 5]);
    for (int i = -3; i <= 3; ++i) power_[static_cast<size_t>(kBins / 2 + i)] = beside;
}

void DisplayTap::reset_peaks() {
    std::lock_guard<std::mutex> g(out_);
    std::fill(peak_.begin(), peak_.end(), -20.f);
}

bool DisplayTap::trace(double lo, double hi, int count, float* level, float* peaks) const {
    std::lock_guard<std::mutex> g(out_);
    if (shown_centre_ == 0 || count < 1) return false;
    const double bin = Source::kRate / kBins, start = shown_centre_ - Source::kRate / 2, per = (hi - lo) / count / bin;
    // Zoomed out, a column covers many steps: their average over small groups calms the noise, and
    // the highest group and the highest step keep thin lines visible.
    constexpr float kLine = 9;  // the noise by itself stays below this
    const int group = std::clamp(static_cast<int>(per / 4), 1, 16);
    auto fill = [&](const std::vector<float>& from, float* to) {
        for (int i = 0; i < count; ++i) {
            const double at = (lo - start) / bin + i * per;
            if (at < 0 || at + per >= kBins) {
                to[i] = kNothing;
                continue;
            }
            const int a = static_cast<int>(at);
            if (per < 1.5) {  // zoomed in: a line from step to step
                const float t = static_cast<float>(at - a);
                to[i] = from[static_cast<size_t>(a)] * (1 - t) + from[static_cast<size_t>(std::min(a + 1, kBins - 1))] * t;
                continue;
            }
            const int e = std::min(kBins, static_cast<int>(at + per) + 1);
            float top = -200, line = -200;
            for (int g0 = a; g0 < e; g0 += group) {
                float sum = 0;
                const int g1 = std::min(e, g0 + group);
                for (int b = g0; b < g1; ++b) sum += from[static_cast<size_t>(b)], line = std::max(line, from[static_cast<size_t>(b)]);
                top = std::max(top, sum / static_cast<float>(g1 - g0));
            }
            to[i] = group > 1 ? std::max(top, line - kLine) : top;
        }
    };
    fill(shown_, level);
    if (peaks) fill(peak_, peaks);
    return true;
}
