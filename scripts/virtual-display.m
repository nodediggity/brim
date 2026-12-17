// Makes a 2× virtual display the main display, and keeps it while it runs. For CI machines, whose one display is 1×.
// CGVirtualDisplay is private API, used only here, never by Brim.
#import <AppKit/AppKit.h>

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

static CGDisplayModeRef modeAt2x(CGDirectDisplayID display, size_t width, size_t height) {
    NSArray *modes = CFBridgingRelease(CGDisplayCopyAllDisplayModes(display, (__bridge CFDictionaryRef) @{
        (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES
    }));
    for (id object in modes) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)object;
        if (CGDisplayModeGetWidth(mode) == width && CGDisplayModeGetHeight(mode) == height
            && CGDisplayModeGetPixelWidth(mode) == 2 * width) return mode;
    }
    return NULL;
}

int main(void) {
    @autoreleasepool {
        const unsigned int width = 1440, height = 900;
        CGVirtualDisplayDescriptor *descriptor = [[NSClassFromString(@"CGVirtualDisplayDescriptor") alloc] init];
        descriptor.queue = dispatch_get_main_queue();
        descriptor.name = @"Brim CI";
        descriptor.maxPixelsWide = 2 * width;
        descriptor.maxPixelsHigh = 2 * height;
        descriptor.sizeInMillimeters = CGSizeMake(2 * width * 25.4 / 220, 2 * height * 25.4 / 220);
        descriptor.productID = 0xB417;
        descriptor.vendorID = 0xB417;
        descriptor.serialNum = 1;
        CGVirtualDisplay *display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
        if (!display) { fprintf(stderr, "error: no virtual display\n"); return 1; }

        CGVirtualDisplaySettings *settings = [[NSClassFromString(@"CGVirtualDisplaySettings") alloc] init];
        settings.hiDPI = 1;
        // With both modes, macOS offers width × height at 2×; with the larger alone it doesn't.
        Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
        settings.modes = @[
            [[modeClass alloc] initWithWidth:2 * width height:2 * height refreshRate:60],
            [[modeClass alloc] initWithWidth:width height:height refreshRate:60],
        ];
        if (![display applySettings:settings]) { fprintf(stderr, "error: the virtual display took no settings\n"); return 1; }

        CGDirectDisplayID virtual = display.displayID;
        CGDisplayModeRef mode = NULL;
        for (int tries = 0; !mode && tries < 50; tries++) {
            [NSThread sleepForTimeInterval:0.1];
            mode = modeAt2x(virtual, width, height);
        }
        if (!mode) { fprintf(stderr, "error: the virtual display has no 2× mode\n"); return 1; }

        // The main display is the one at the origin, so the others move to the right of it.
        CGDisplayConfigRef config;
        CGBeginDisplayConfiguration(&config);
        CGConfigureDisplayWithDisplayMode(config, virtual, mode, NULL);
        CGConfigureDisplayOrigin(config, virtual, 0, 0);
        CGDirectDisplayID displays[8];
        uint32_t count = 0;
        CGGetActiveDisplayList(8, displays, &count);
        for (uint32_t i = 0; i < count; i++) {
            if (displays[i] != virtual) CGConfigureDisplayOrigin(config, displays[i], (int32_t)width, 0);
        }
        CGError error = CGCompleteDisplayConfiguration(config, kCGConfigureForSession);
        if (error != kCGErrorSuccess) { fprintf(stderr, "error: display configuration failed (%d)\n", error); return 1; }

        printf("virtual display %u, %u × %u points at 2×, is the main display\n", virtual, width, height);
        fflush(stdout);
        [[NSRunLoop mainRunLoop] run];
    }
    return 0;
}
