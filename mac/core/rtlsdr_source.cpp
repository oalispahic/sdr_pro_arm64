// RTL2832U receivers over USB, through librtlsdr: every dongle of the family, whatever its tuner.
#include "source.h"

#include "rtlsdr_source.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstring>
#include <deque>
#include <rtl-sdr.h>
#include <thread>

RtlSettings rtl_settings;

namespace {
std::mutex info_guard;
RtlInfo info_now;

double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

constexpr double kHf = 24e6;  // below this most tuners hear nothing

class RtlSource final : public Source {
public:
    ~RtlSource() override {
        stop();
        if (dev_ && bias_) rtlsdr_set_bias_tee(dev_, 0);
        if (dev_) rtlsdr_close(dev_);
        std::lock_guard<std::mutex> g(info_guard);
        info_now = {};
    }

    bool open_device(std::string& error) {
        const uint32_t count = rtlsdr_get_device_count();
        if (!count) {
            error = "No SDR found";
            return false;
        }
        int r = -1;
        for (uint32_t i = 0; i < count && r < 0; ++i) r = rtlsdr_open(&dev_, i);  // the first that is free
        if (r < 0) {
            dev_ = nullptr;
            error = "The SDR is there, but another app is using it.";
            return false;
        }
        type_ = rtlsdr_get_tuner_type(dev_);
        TunerRange range{};
        if (!tuner_range(type_, range)) {
            error = "This SDR has a tuner the driver doesn't know.";
            return false;
        }
        char maker[256]{}, product[256]{}, serial[256]{};
        rtlsdr_get_usb_strings(dev_, maker, product, serial);
        v4_ = !std::strcmp(maker, "RTLSDRBlog") && !std::strcmp(product, "Blog V4");
        name_ = std::string("RTL2832U, ") + range.name + (v4_ ? " (Blog V4)" : "");
        lo_ = range.lo, hi_ = range.hi;
        if (rtlsdr_set_sample_rate(dev_, static_cast<uint32_t>(kRate)) < 0) {
            error = "The SDR refused the sample rate.";
            return false;
        }
        rtlsdr_set_agc_mode(dev_, 0);
        const int n = rtlsdr_get_tuner_gains(dev_, nullptr);
        if (n > 0) {
            gains_.resize(static_cast<size_t>(n));
            rtlsdr_get_tuner_gains(dev_, gains_.data());
            std::sort(gains_.begin(), gains_.end());
        }
        settings(true);
        if (rtlsdr_reset_buffer(dev_) < 0) {
            error = "The SDR didn't start.";
            return false;
        }
        running_ = true;
        thread_ = std::thread([this] {
            rtlsdr_read_async(dev_, [](unsigned char* d, uint32_t len, void* self) { static_cast<RtlSource*>(self)->arrived(d, len); }, this, kBuffers, kBlock);
            std::lock_guard<std::mutex> g(m_);
            running_ = false;
            cv_.notify_all();
        });
        return true;
    }

    bool tune(double hz) override {
        freq_ = hz;
        const bool direct = rtl_settings.direct && !v4_ && hz < kHf;
        if (direct != direct_) {
            direct_ = direct;
            rtlsdr_set_direct_sampling(dev_, direct ? 2 : 0);
            if (!direct) gain(gain_set_);  // the tuner was started afresh
        }
        // A tuner that can't lock here (the E4000 has a hole near 1.2 GHz) is not a lost receiver.
        rtlsdr_set_center_freq(dev_, static_cast<uint32_t>(std::llround(hz)));
        std::lock_guard<std::mutex> g(m_);
        settle();
        return running_;
    }

    bool read(std::vector<uint8_t>& iq, bool& timed_out) override {
        timed_out = false;
        if (rtl_settings.serial != seen_) settings(false);
        {
            std::unique_lock<std::mutex> g(m_);
            if (!cv_.wait_for(g, std::chrono::milliseconds(500), [this] { return !queue_.empty() || !running_; })) {
                timed_out = true;
                return ++silent_ < 6;  // three seconds without a sample: stuck
            }
            if (queue_.empty()) return false;
            silent_ = 0;
            iq.swap(queue_.front());
            spare_.push_back(std::move(queue_.front()));
            queue_.pop_front();
            lost_ = dropped_;
        }
        if (own_agc()) follow(iq);
        return true;
    }

    std::string name() const override { return name_; }

private:
    static constexpr uint32_t kBuffers = 32, kBlock = 65536;  // 0.4 s of slack, 13.7 ms each
    static constexpr size_t kMost = 64;

    void stop() {
        if (!thread_.joinable()) return;
        for (;;) {  // cancelling does nothing until the stream has really begun
            {
                std::lock_guard<std::mutex> g(m_);
                if (!running_) break;
            }
            rtlsdr_cancel_async(dev_);
            std::this_thread::sleep_for(std::chrono::milliseconds(10));
        }
        thread_.join();
    }

    // With the lock: forget what was received before now, and until the tuner has settled.
    void settle() {
        fresh_after_ = now() + 0.012 + kBlock / 2 / kRate;
        while (!queue_.empty()) spare_.push_back(std::move(queue_.front())), queue_.pop_front();
        counting_ = false;
    }

    void arrived(const unsigned char* d, uint32_t len) {
        const double at = now();  // about when the last sample of this block was taken
        std::lock_guard<std::mutex> g(m_);
        if (at < fresh_after_ || len < 2) return;
        // Blocks lost on the way are not reported, so count them by the clock: they come at a
        // steady pace, give or take how USB delivers them.
        const double block = len / 2 / kRate;
        if (!counting_) first_at_ = at, received_ = behind_ = 0, counting_ = true;
        const double behind = (at - first_at_) / block - received_;
        if (behind > behind_ + 4) dropped_ += static_cast<uint64_t>(behind - behind_ + 0.5), behind_ = behind;
        else behind_ += 0.002 * (behind - behind_);
        received_ += 1;
        if (queue_.size() >= kMost) {
            spare_.push_back(std::move(queue_.front()));
            queue_.pop_front();
            ++dropped_;
        }
        std::vector<uint8_t> b;
        if (!spare_.empty()) b = std::move(spare_.back()), spare_.pop_back();
        b.assign(d, d + len);
        queue_.push_back(std::move(b));
        cv_.notify_one();
    }

    // ---- gain

    // These tuners have no automatic gain of their own that librtlsdr can turn on.
    bool own_agc() const { return gain_set_ == RtlSettings::kAuto && (type_ == RTLSDR_TUNER_FC0012 || type_ == RTLSDR_TUNER_FC2580) && gains_.size() > 1 && !direct_; }

    void gain(int tenths) {
        gain_set_ = tenths;
        if (own_agc()) {
            step_ = gains_.size() - 1;
            use(gains_[step_]);
        } else if (tenths == RtlSettings::kAuto) {
            rtlsdr_set_tuner_gain_mode(dev_, 0);
            tell(0);
        } else {
            rtlsdr_set_tuner_gain_mode(dev_, 1);
            if (!gains_.empty()) use(*std::min_element(gains_.begin(), gains_.end(), [&](int a, int b) { return std::abs(a - tenths) < std::abs(b - tenths); }));
        }
    }

    void use(int tenths) {
        rtlsdr_set_tuner_gain(dev_, tenths);
        tell(tenths);
    }

    void tell(int tenths) {
        std::lock_guard<std::mutex> g(info_guard);
        info_now = {name_, gains_, tenths};
    }

    // Down at once when the converter overflows, up again only after two calm seconds with room to spare.
    void follow(const std::vector<uint8_t>& iq) {
        int clipped = 0, top = 0, looked = 0;
        for (size_t i = 0; i < iq.size(); i += 7, ++looked) {
            const int v = std::abs(static_cast<int>(iq[i]) - 128);
            clipped += v >= 127;
            top = std::max(top, v);
        }
        if (held_ > 0) --held_;
        if (clipped > looked / 200 && step_ > 0 && !held_) {
            use(gains_[--step_]);
            held_ = 6;
            calm_ = 0;
        } else if (top < 28 && step_ + 1 < gains_.size()) {  // the largest step up is under 11 dB
            if (++calm_ > 146) use(gains_[++step_]), calm_ = 0, held_ = 6;
        } else {
            calm_ = 0;
        }
    }

    void settings(bool first) {
        seen_ = rtl_settings.serial;
        const bool hf = v4_ || rtl_settings.direct;
        kMin = hf ? kLowest : lo_;
        kMax = hi_;
        if (first || rtl_settings.gain != gain_set_) gain(rtl_settings.gain);
        if (rtl_settings.bias != bias_) rtlsdr_set_bias_tee(dev_, bias_ = rtl_settings.bias);
        if (!first && freq_ > 0 && (rtl_settings.direct && !v4_ && freq_ < kHf) != direct_) tune(freq_);
    }

    rtlsdr_dev_t* dev_{nullptr};
    int type_{0};
    bool v4_{false}, direct_{false}, bias_{false};
    std::string name_{"SDR"};
    double lo_{0}, hi_{0}, freq_{0};
    std::vector<int> gains_;
    int gain_set_{RtlSettings::kAuto}, seen_{0}, held_{0}, calm_{0}, silent_{0};
    size_t step_{0};

    std::thread thread_;
    std::mutex m_;
    std::condition_variable cv_;
    std::deque<std::vector<uint8_t>> queue_;
    std::vector<std::vector<uint8_t>> spare_;
    bool running_{false}, counting_{false};
    double fresh_after_{0}, first_at_{0}, received_{0}, behind_{0};
    uint64_t dropped_{0};
};
}  // namespace

RtlInfo rtl_info() {
    std::lock_guard<std::mutex> g(info_guard);
    return info_now;
}

// From the notes in librtlsdr itself.
bool tuner_range(int type, TunerRange& out) {
    switch (type) {
        case RTLSDR_TUNER_E4000: out = {"E4000", 52e6, 2200e6}; return true;
        case RTLSDR_TUNER_FC0012: out = {"FC0012", 22e6, 948.6e6}; return true;
        case RTLSDR_TUNER_FC0013: out = {"FC0013", 22e6, 1100e6}; return true;
        case RTLSDR_TUNER_FC2580: out = {"FC2580", 146e6, 924e6}; return true;
        case RTLSDR_TUNER_R820T: out = {"R820T", 24e6, 1766e6}; return true;
        case RTLSDR_TUNER_R828D: out = {"R828D", 24e6, 1766e6}; return true;
        default: return false;
    }
}

std::unique_ptr<Source> open_rtlsdr_source(std::string& error) {
    auto s = std::make_unique<RtlSource>();
    if (!s->open_device(error)) return nullptr;
    return s;
}
