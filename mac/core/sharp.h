// The original's own drawing at the full resolution of a Mac's display. Everything it draws on its
// 320 x 170 canvas is drawn again here with the same shapes and the same letters, only finer.
#pragma once
#include <CoreGraphics/CoreGraphics.h>

#include <vector>

#include "gfx.h"

class Sharp : public Canvas::Finer {
public:
    // Where the original's fonts are.
    explicit Sharp(std::string fonts) : folder_(std::move(fonts)) {}
    ~Sharp() override;
    // Draws into c and gives the rows top to bottom of it, `scale` pixels for each of the original's. The caller releases it.
    template <class F>
    CGImageRef draw(Canvas& c, double scale, int top, int bottom, F&& what) {
        begin(c, scale);
        what(c);
        return end(top, bottom);
    }

    void clear(Rgb c) override;
    void clip(int x0, int x1) override;
    void rect(int x, int y, int w, int h, int r, Rgb c, int alpha) override;
    void line(float x0, float y0, float x1, float y1, float thick, Rgb c, int alpha) override;
    void ring(float cx, float cy, float r, float thick, Rgb c, int alpha) override;
    void fill(const std::vector<Canvas::Point>& p, Rgb c, int alpha) override;
    void text(const Font& f, int x, int y, const std::string& s, Rgb c) override;

private:
    struct Face;
    void begin(Canvas& c, double scale);
    CGImageRef end(int top, int bottom);
    void ink(Rgb c, int alpha);
    void pixels();  // what was written straight into the canvas since the last call
    const Face& face(const Font& f);
    std::string folder_;
    std::vector<Face*> faces_;
    Canvas* of_{nullptr};
    CGContextRef g_{nullptr};
    double scale_{0};
    std::vector<uint16_t> blank_;
};
