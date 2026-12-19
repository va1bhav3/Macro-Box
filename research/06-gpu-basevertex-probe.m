// probe: draws one triangle using drawIndexedPrimitives with a given baseVertex and
// reports whether the expected pixels got colored. Reproduces the Apple Paravirtual
// device bug (baseVertex > 65535 draws garbage / nothing).
// Build: clang -fobjc-arc -framework Metal -framework Foundation 06-gpu-basevertex-probe.m -o /tmp/probe
// Run:   /tmp/probe 65535   then   /tmp/probe 65536
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static NSString *src = @
"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct V { float2 p [[attribute(0)]]; };\n"
"struct O { float4 pos [[position]]; };\n"
"vertex O vs(V v [[stage_in]]) { O o; o.pos = float4(v.p, 0, 1); return o; }\n"
"fragment float4 fs() { return float4(1,0,0,1); }\n";

int main(int argc, char **argv) {
  @autoreleasepool {
    int base = argc > 1 ? atoi(argv[1]) : 70000;
    id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
    printf("device: %s\n", dev.name.UTF8String);
    NSError *err = nil;
    id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
    if (!lib) { printf("lib error %s\n", err.description.UTF8String); return 2; }
    MTLVertexDescriptor *vd = [MTLVertexDescriptor vertexDescriptor];
    vd.attributes[0].format = MTLVertexFormatFloat2; vd.attributes[0].offset = 0; vd.attributes[0].bufferIndex = 0;
    vd.layouts[0].stride = 8; vd.layouts[0].stepFunction = MTLVertexStepFunctionPerVertex;
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [lib newFunctionWithName:@"vs"]; pd.fragmentFunction = [lib newFunctionWithName:@"fs"];
    pd.vertexDescriptor = vd; pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
    id<MTLRenderPipelineState> ps = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    if (!ps) { printf("pso error %s\n", err.description.UTF8String); return 2; }
    // Vertex buffer: garbage everywhere except our triangle at [base, base+3)
    int n = (base > 0 ? base : 0) + 16;
    id<MTLBuffer> vb = [dev newBufferWithLength:n * 8 options:MTLResourceStorageModeShared];
    float *f = vb.contents;
    for (int i = 0; i < n * 2; i++) f[i] = 50.0f; // far off-screen ("stretched" if used)
    float tri[6] = {-1,-1, 1,-1, -1,1}; // lower-left half of the screen
    memcpy(f + base * 2, tri, sizeof tri);
    uint32_t idx[3] = {0,1,2};
    id<MTLBuffer> ib = [dev newBufferWithBytes:idx length:sizeof idx options:MTLResourceStorageModeShared];
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
    td.usage = MTLTextureUsageRenderTarget; td.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [dev newTextureWithDescriptor:td];
    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = tex; rp.colorAttachments[0].loadAction = MTLLoadActionClear;
    rp.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,1); rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLCommandQueue> q = [dev newCommandQueue];
    id<MTLCommandBuffer> cb = [q commandBuffer];
    id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
    printf("encoder class: %s\n", object_getClassName(e));
    [e setRenderPipelineState:ps];
    [e setVertexBuffer:vb offset:0 atIndex:0];
    [e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:3 indexType:MTLIndexTypeUInt32 indexBuffer:ib indexBufferOffset:0 instanceCount:1 baseVertex:base baseInstance:0];
    [e endEncoding]; [cb commit]; [cb waitUntilCompleted];
    uint8_t px[64*64*4];
    [tex getBytes:px bytesPerRow:64*4 fromRegion:MTLRegionMake2D(0,0,64,64) mipmapLevel:0];
    int red = 0; for (int i = 0; i < 64*64; i++) if (px[i*4] > 200) red++;
    // expect ~half the pixels (lower-left triangle) red
    printf("baseVertex=%d red_pixels=%d/4096 -> %s\n", base, red, (red > 1800 && red < 2300) ? "OK" : "WRONG");
    return (red > 1800 && red < 2300) ? 0 : 1;
  }
}
