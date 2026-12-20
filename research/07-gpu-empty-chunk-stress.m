// stress: hammers command-buffer segment splitting (many encoders, varied inline data)
// to exercise the code path behind the paravirtual driver's empty-chunk assert.
// Build: clang -fobjc-arc -framework Metal -framework Foundation 07-gpu-empty-chunk-stress.m -o /tmp/stress
// Run:   /tmp/stress 60   (seconds)
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <stdlib.h>
int main(int argc, char **argv) {
  @autoreleasepool {
    int secs = argc > 1 ? atoi(argv[1]) : 30;
    id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
    id<MTLCommandQueue> q = [dev newCommandQueue];
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
    td.usage = MTLTextureUsageRenderTarget; td.storageMode = MTLStorageModePrivate;
    id<MTLTexture> t = [dev newTextureWithDescriptor:td];
    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = t; rp.colorAttachments[0].loadAction = MTLLoadActionClear; rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    static uint8_t junk[4096];
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:secs];
    unsigned long n = 0; srand(1);
    while ([end timeIntervalSinceNow] > 0) {
      @autoreleasepool {
        id<MTLCommandBuffer> cb = [q commandBuffer];
        int encs = 1 + rand() % 400;
        for (int e = 0; e < encs; e++) {
          id<MTLRenderCommandEncoder> re = [cb renderCommandEncoderWithDescriptor:rp];
          int k = rand() % 6;
          for (int j = 0; j < k; j++) [re setVertexBytes:junk length:4 * (1 + rand() % 1000) atIndex:j];
          [re endEncoding];
          n++;
        }
        [cb commit];
        if ((rand() % 8) == 0) [cb waitUntilCompleted];
      }
    }
    printf("survived: %lu encoders\n", n);
  }
}
