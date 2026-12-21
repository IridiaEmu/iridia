// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

void* IridiaCreateMetalLayer(unsigned width, unsigned height) {
    CAMetalLayer* layer = [CAMetalLayer layer];
    layer.device = MTLCreateSystemDefaultDevice();
    layer.frame = CGRectMake(0, 0, width, height);
    layer.contentsScale = 1.0;
    layer.displaySyncEnabled = NO;
    layer.drawableSize = CGSizeMake(width, height);
    return (__bridge_retained void*)layer;
}
