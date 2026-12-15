#import <Cocoa/Cocoa.h>

#include <cstdint>
#include <cstdio>

namespace {

void rounded(NSRect frame, CGFloat radius, NSColor* color) {
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:radius yRadius:radius] fill];
}

void drawIcon() {
    NSBezierPath* outline = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(70, 70, 884, 884)
                                                          xRadius:220 yRadius:220];
    NSGradient* gradient = [[NSGradient alloc]
        initWithStartingColor:[NSColor colorWithSRGBRed:0.23 green:0.43 blue:0.35 alpha:1.0]
                  endingColor:[NSColor colorWithSRGBRed:0.07 green:0.18 blue:0.14 alpha:1.0]];
    [gradient drawInBezierPath:outline angle:274];
    NSColor* pale = [NSColor colorWithSRGBRed:0.73 green:0.93 blue:0.84 alpha:1.0];
    NSColor* soft = [NSColor colorWithSRGBRed:0.37 green:0.59 blue:0.49 alpha:1.0];

    rounded(NSMakeRect(247, 604, 530, 147), 40, pale);
    rounded(NSMakeRect(522, 666, 183, 26), 13,
            [NSColor colorWithSRGBRed:0.19 green:0.36 blue:0.29 alpha:1.0]);
    for (int column = 0; column < 3; ++column) {
        const CGFloat left = 247 + column * 184;
        rounded(NSMakeRect(left, 430, 162, 130), 34, soft);
        rounded(NSMakeRect(left, 270, 162, 130), 34, column == 2 ? pale : soft);
    }
    NSColor* mark = [NSColor colorWithSRGBRed:0.12 green:0.31 blue:0.23 alpha:1.0];
    rounded(NSMakeRect(662, 317, 68, 11), 5, mark);
    rounded(NSMakeRect(662, 342, 68, 11), 5, mark);
}

NSData* iconAtSize(int pixels) {
    NSBitmapImageRep* bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nullptr
        pixelsWide:pixels pixelsHigh:pixels bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext* context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = context;
    [[NSColor clearColor] setFill];
    NSRectFillUsingOperation(NSMakeRect(0, 0, pixels, pixels), NSCompositingOperationCopy);
    NSAffineTransform* transform = [NSAffineTransform transform];
    [transform scaleBy:pixels / 1024.0];
    [transform concat];
    drawIcon();
    [NSGraphicsContext restoreGraphicsState];
    return [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

void appendLength(NSMutableData* output, std::uint32_t length) {
    const unsigned char bytes[] = {
        static_cast<unsigned char>(length >> 24), static_cast<unsigned char>(length >> 16),
        static_cast<unsigned char>(length >> 8), static_cast<unsigned char>(length),
    };
    [output appendBytes:bytes length:sizeof(bytes)];
}

bool writeIcon(NSString* path) {
    struct IconSize { const char* type; int pixels; };
    constexpr IconSize sizes[] = {
        {"icp4", 16}, {"icp5", 32}, {"icp6", 64}, {"ic07", 128}, {"ic08", 256},
        {"ic09", 512}, {"ic10", 1024}, {"ic11", 32}, {"ic12", 64}, {"ic13", 256}, {"ic14", 512},
    };
    NSMutableData* chunks = [NSMutableData data];
    for (const auto& size : sizes) {
        NSData* png = iconAtSize(size.pixels);
        if (!png.length) {
            return false;
        }
        [chunks appendBytes:size.type length:4];
        appendLength(chunks, static_cast<std::uint32_t>(png.length + 8));
        [chunks appendData:png];
    }
    NSMutableData* file = [NSMutableData dataWithBytes:"icns" length:4];
    appendLength(file, static_cast<std::uint32_t>(chunks.length + 8));
    [file appendData:chunks];
    return [file writeToFile:path atomically:YES];
}

}  // namespace

int main(int argc, char* argv[]) {
    @autoreleasepool {
        if (argc != 2) {
            return 2;
        }
        if (!writeIcon([NSString stringWithUTF8String:argv[1]])) {
            std::fputs("Das Programmsymbol konnte nicht gespeichert werden.\n", stderr);
            return 1;
        }
        return 0;
    }
}
