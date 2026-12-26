// The offline map for a large window: the same data as src/geo.cpp and src/streets.cpp draw on the small
// screen, drawn as smooth shapes at any size. It only reads its files, so it may draw on any thread.
#pragma once
#include <CoreGraphics/CoreGraphics.h>

#include <functional>
#include <memory>
#include <string>

struct BigView {
    double lat{0}, lon{0};  // the middle
    double per{1};          // km to a point on the screen
    double w{0}, h{0};      // points
    double scale{2};        // pixels to a point
};

class BigMap {
public:
    explicit BigMap(const std::string& folder);
    ~BigMap();
    bool ready() const;
    // Null when stop() said so on the way. The caller releases it.
    CGImageRef draw(const BigView& v, const std::function<bool()>& stop) const;

private:
    struct Files;
    std::unique_ptr<Files> files_;
};
