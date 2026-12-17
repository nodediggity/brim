// Experiment: a 2x virtual display, made the main display, kept while this runs.
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property (retain, nonatomic) dispatch_queue_t queue;
@property (retain, nonatomic) NSString *name;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int vendorID;
@property (nonatomic) unsigned int serialNum;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end
@interface CGVirtualDisplaySettings : NSObject
@property (retain, nonatomic) NSArray *modes;
@property (nonatomic) unsigned int hiDPI;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@property (readonly, nonatomic) unsigned int displayID;
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        unsigned int width = argc > 1 ? atoi(argv[1]) : 1440, height = argc > 2 ? atoi(argv[2]) : 900;
        CGVirtualDisplayDescriptor *descriptor = [[NSClassFromString(@"CGVirtualDisplayDescriptor") alloc] init];
        descriptor.queue = dispatch_get_main_queue();
        descriptor.name = @"Brim CI 2x";
        descriptor.maxPixelsWide = width * 2;
        descriptor.maxPixelsHigh = height * 2;
        descriptor.sizeInMillimeters = CGSizeMake(width * 2 * 25.4 / 220, height * 2 * 25.4 / 220);
        descriptor.productID = 0xB417; descriptor.vendorID = 0xB417; descriptor.serialNum = 1;
        CGVirtualDisplay *display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
        if (!display) { fprintf(stderr, "error: no virtual display\n"); return 1; }

        CGVirtualDisplaySettings *settings = [[NSClassFromString(@"CGVirtualDisplaySettings") alloc] init];
        settings.hiDPI = 1;
        settings.modes = @[
            [[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:width * 2 height:height * 2 refreshRate:60],
            [[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:width height:height refreshRate:60],
        ];
        if (![display applySettings:settings]) { fprintf(stderr, "error: settings not applied\n"); return 1; }
        CGDirectDisplayID id = display.displayID;
        printf("virtual display %u\n", id);
        [NSThread sleepForTimeInterval:2];

        CFArrayRef modes = CGDisplayCopyAllDisplayModes(id, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES});
        CGDisplayModeRef chosen = NULL;
        for (CFIndex i = 0; i < CFArrayGetCount(modes); i++) {
            CGDisplayModeRef mode = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
            printf("mode %zux%zu points, %zux%zu pixels\n", CGDisplayModeGetWidth(mode), CGDisplayModeGetHeight(mode),
                   CGDisplayModeGetPixelWidth(mode), CGDisplayModeGetPixelHeight(mode));
            if (CGDisplayModeGetPixelWidth(mode) == 2 * CGDisplayModeGetWidth(mode) && CGDisplayModeGetWidth(mode) == width) chosen = mode;
        }

        CGDisplayConfigRef config;
        CGBeginDisplayConfiguration(&config);
        if (chosen) CGConfigureDisplayWithDisplayMode(config, id, chosen, NULL);
        CGConfigureDisplayOrigin(config, id, 0, 0);
        CGDirectDisplayID others[8]; uint32_t count = 0;
        CGGetActiveDisplayList(8, others, &count);
        for (uint32_t i = 0; i < count; i++) if (others[i] != id) CGConfigureDisplayOrigin(config, others[i], (int32_t)width, 0);
        CGError error = CGCompleteDisplayConfiguration(config, kCGConfigureForSession);
        printf("configured: %d, chosen mode: %s, main display now %u\n", error, chosen ? "yes" : "no", CGMainDisplayID());
        fflush(stdout);
        [[NSRunLoop mainRunLoop] run];
    }
    return 0;
}
