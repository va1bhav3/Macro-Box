// MBGPUFix: works around a bug in Apple's paravirtual GPU driver (macOS VMs).
//
// The guest driver encodes the baseVertex of indexed draws in 16 bits, so
// drawIndexedPrimitives:... with baseVertex outside [-32768, 65535] fetches the
// wrong vertices: objects come out stretched across the screen, or vanish.
//
// Fix: for such draws, shift every per-vertex vertex buffer's offset by
// baseVertex * stride and draw with baseVertex = 0. The GPU sees identical vertex
// data, and the driver never has to encode a large baseVertex.
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <os/lock.h>
#include <stdio.h>

#define MAX_VB 31
static const NSInteger kMaxBase = 65535, kMinBase = -32768;

// ---------- per-pipeline vertex strides ----------
typedef struct { uint32_t stride[MAX_VB]; uint32_t mask; } MBStrides;  // mask bit i => buffer i is per-vertex
static const void *kStridesKey = &kStridesKey;

static void attachStrides(id pso, MTLVertexDescriptor *vd) {
    if (!pso || !vd) return;
    MBStrides s = {0};
    for (int i = 0; i < MAX_VB; i++) {
        MTLVertexBufferLayoutDescriptor *l = vd.layouts[i];
        if (l.stride && l.stepFunction == MTLVertexStepFunctionPerVertex) { s.stride[i] = (uint32_t)l.stride; s.mask |= 1u << i; }
    }
    if (s.mask) objc_setAssociatedObject(pso, kStridesKey, [NSData dataWithBytes:&s length:sizeof s], OBJC_ASSOCIATION_RETAIN);
}

// ---------- per-encoder bound state ----------
@interface MBEncState : NSObject { @public __unsafe_unretained id<MTLBuffer> buf[MAX_VB]; NSUInteger off[MAX_VB]; MBStrides strides; BOOL hasStrides; }
@end
@implementation MBEncState @end
static const void *kStateKey = &kStateKey;
static MBEncState *stateOf(id enc) {
    MBEncState *s = objc_getAssociatedObject(enc, kStateKey);
    if (!s) { s = [MBEncState new]; objc_setAssociatedObject(enc, kStateKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return s;
}

static unsigned long gFixed, gSkipped;
static FILE *gLog;
static void logf_(const char *fmt, ...) {
    if (!gLog) return;
    va_list ap; va_start(ap, fmt); vfprintf(gLog, fmt, ap); va_end(ap); fflush(gLog);
}

// ---------- originals ----------
static IMP o_setPSO, o_setVB, o_setVBOff, o_setVBs, o_draw, o_drawNoBI;

static void h_setPSO(id self, SEL _cmd, id pso) {
    MBEncState *s = stateOf(self);
    NSData *d = pso ? objc_getAssociatedObject(pso, kStridesKey) : nil;
    s->hasStrides = d != nil;
    if (d) memcpy(&s->strides, d.bytes, sizeof(MBStrides));
    ((void (*)(id, SEL, id))o_setPSO)(self, _cmd, pso);
}
static void h_setVB(id self, SEL _cmd, id buf, NSUInteger off, NSUInteger idx) {
    if (idx < MAX_VB) { MBEncState *s = stateOf(self); s->buf[idx] = buf; s->off[idx] = off; }
    ((void (*)(id, SEL, id, NSUInteger, NSUInteger))o_setVB)(self, _cmd, buf, off, idx);
}
static void h_setVBOff(id self, SEL _cmd, NSUInteger off, NSUInteger idx) {
    if (idx < MAX_VB) stateOf(self)->off[idx] = off;
    ((void (*)(id, SEL, NSUInteger, NSUInteger))o_setVBOff)(self, _cmd, off, idx);
}
static void h_setVBs(id self, SEL _cmd, const id __unsafe_unretained *bufs, const NSUInteger *offs, NSRange r) {
    MBEncState *s = stateOf(self);
    for (NSUInteger i = 0; i < r.length; i++) {
        NSUInteger idx = r.location + i;
        if (idx < MAX_VB) { s->buf[idx] = bufs ? bufs[i] : nil; s->off[idx] = offs ? offs[i] : 0; }
    }
    ((void (*)(id, SEL, const id __unsafe_unretained *, const NSUInteger *, NSRange))o_setVBs)(self, _cmd, bufs, offs, r);
}

typedef void (*DrawFn)(id, SEL, MTLPrimitiveType, NSUInteger, MTLIndexType, id, NSUInteger, NSUInteger, NSInteger, NSUInteger);

static BOOL rebase(id self, NSInteger base, BOOL apply) {
    MBEncState *s = stateOf(self);
    if (!s->hasStrides) return NO;
    SEL sel = @selector(setVertexBufferOffset:atIndex:);
    for (int i = 0; i < MAX_VB; i++) {
        if (!(s->strides.mask & (1u << i)) || !s->buf[i]) continue;
        NSInteger shifted = (NSInteger)s->off[i] + base * (NSInteger)s->strides.stride[i];
        if (apply && (shifted < 0 || (shifted & 3))) return NO;   // can't express; leave draw alone
        if (!apply) continue;
    }
    if (!apply) return YES;
    for (int i = 0; i < MAX_VB; i++) {
        if (!(s->strides.mask & (1u << i)) || !s->buf[i]) continue;
        NSUInteger shifted = (NSUInteger)((NSInteger)s->off[i] + base * (NSInteger)s->strides.stride[i]);
        ((void (*)(id, SEL, NSUInteger, NSUInteger))o_setVBOff)(self, sel, shifted, (NSUInteger)i);
    }
    return YES;
}
static void restore(id self) {
    MBEncState *s = stateOf(self);
    SEL sel = @selector(setVertexBufferOffset:atIndex:);
    for (int i = 0; i < MAX_VB; i++) {
        if (!(s->strides.mask & (1u << i)) || !s->buf[i]) continue;
        ((void (*)(id, SEL, NSUInteger, NSUInteger))o_setVBOff)(self, sel, s->off[i], (NSUInteger)i);
    }
}

static void h_draw(id self, SEL _cmd, MTLPrimitiveType pt, NSUInteger cnt, MTLIndexType it, id ib, NSUInteger ibo, NSUInteger inst, NSInteger base, NSUInteger bi) {
    if ((base > kMaxBase || base < kMinBase) && rebase(self, base, YES)) {
        ((DrawFn)o_draw)(self, _cmd, pt, cnt, it, ib, ibo, inst, 0, bi);
        restore(self);
        if ((++gFixed & 0x3FFF) == 1) logf_("MBGPUFix: fixed %lu draws (last baseVertex %ld)\n", gFixed, (long)base);
        return;
    }
    if (base > kMaxBase || base < kMinBase) { if ((++gSkipped & 0x3FF) == 1) logf_("MBGPUFix: could not fix %lu draws (no vertex descriptor?)\n", gSkipped); }
    ((DrawFn)o_draw)(self, _cmd, pt, cnt, it, ib, ibo, inst, base, bi);
}

// ---------- pipeline creation hooks (device) ----------
static IMP o_newPSO, o_newPSOrefl;
static id h_newPSO(id self, SEL _cmd, MTLRenderPipelineDescriptor *d, NSError **e) {
    id p = ((id (*)(id, SEL, id, NSError **))o_newPSO)(self, _cmd, d, e);
    attachStrides(p, d.vertexDescriptor); return p;
}
static id h_newPSOrefl(id self, SEL _cmd, MTLRenderPipelineDescriptor *d, MTLPipelineOption o, id *r, NSError **e) {
    id p = ((id (*)(id, SEL, id, MTLPipelineOption, id *, NSError **))o_newPSOrefl)(self, _cmd, d, o, r, e);
    attachStrides(p, d.vertexDescriptor); return p;
}
static IMP o_newPSOasync, o_newPSOasyncRefl;
static void h_newPSOasync(id self, SEL _cmd, MTLRenderPipelineDescriptor *d, void (^done)(id, NSError *)) {
    MTLVertexDescriptor *vd = [d.vertexDescriptor copy];
    ((void (*)(id, SEL, id, id))o_newPSOasync)(self, _cmd, d, ^(id p, NSError *err) { attachStrides(p, vd); done(p, err); });
}
static void h_newPSOasyncRefl(id self, SEL _cmd, MTLRenderPipelineDescriptor *d, MTLPipelineOption o, void (^done)(id, id, NSError *)) {
    MTLVertexDescriptor *vd = [d.vertexDescriptor copy];
    ((void (*)(id, SEL, id, MTLPipelineOption, id))o_newPSOasyncRefl)(self, _cmd, d, o, ^(id p, id r, NSError *err) { attachStrides(p, vd); done(p, r, err); });
}

// ---------- crash guard: empty-chunk assert in -[AppleParavirtCommandBuffer endCurrentChunk] ----------
// The driver asserts (and aborts the app) if a command-buffer segment is split while its
// current chunk is still empty: "Assertion failed: (_commandCurrentStorage.currentOffset)".
// splitWithNewSegment: is the only caller that hits this. When the chunk is empty we close it
// as a zero-length chunk ourselves and hide it from endCurrentChunk, which then just returns.
typedef struct { void *resource; char *bufferPointer; uint64_t size; uint32_t currentOffset; } MBStorageEntry;
typedef struct { uint32_t a, len; } MBExecChunk;
static ptrdiff_t gStorageOff = -1, gChunkOff = -1;
static IMP o_split;
static unsigned long gGuarded;
static void h_split(id self, SEL _cmd, BOOL continuation) {
    if (gStorageOff >= 0 && gChunkOff >= 0) {
        MBStorageEntry *st = (MBStorageEntry *)((char *)(__bridge void *)self + gStorageOff);
        MBExecChunk *chunk = *(MBExecChunk **)((char *)(__bridge void *)self + gChunkOff);
        if (st->bufferPointer && st->currentOffset == 0) {
            if (chunk) chunk->len = 0;
            *(uint32_t *)st->bufferPointer = 0;
            st->bufferPointer = NULL;            // endCurrentChunk now logs and returns instead of aborting
            ++gGuarded;
            logf_("MBGPUFix: prevented empty-chunk crash #%lu\n", gGuarded);
        }
    }
    ((void (*)(id, SEL, BOOL))o_split)(self, _cmd, continuation);
}

static IMP swap(Class c, SEL s, IMP n) {
    Method m = class_getInstanceMethod(c, s);
    if (!m) { logf_("MBGPUFix: %s lacks %s\n", class_getName(c), sel_getName(s)); return NULL; }
    return method_setImplementation(m, n);
}

__attribute__((constructor)) static void MBGPUFixInit(void) {
    @autoreleasepool {
        // Only patch the processes we mean to (default: Roblox). When loaded through
        // a session-wide DYLD_INSERT_LIBRARIES, every other app just ignores us.
        const char *procs = getenv("MBGPUFIX_PROCS");
        NSArray *allow = [@(procs ? procs : "RobloxPlayer") componentsSeparatedByString:@","];
        if (![allow containsObject:@(getprogname())] && ![allow containsObject:@"*"]) return;
        const char *lp = getenv("MBGPUFIX_LOG");
        gLog = fopen(lp ? lp : "/tmp/mbgpufix.log", "a");
        id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
        if (!dev) return;
        BOOL force = getenv("MBGPUFIX_FORCE") != NULL;
        if (!force && ![dev.name containsString:@"Paravirtual"]) { logf_("MBGPUFix: %s is not a paravirtual GPU; inactive\n", dev.name.UTF8String); return; }

        // Find the concrete encoder class by making a throwaway encoder.
        MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:4 height:4 mipmapped:NO];
        td.usage = MTLTextureUsageRenderTarget; td.storageMode = MTLStorageModePrivate;
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
        rp.colorAttachments[0].texture = [dev newTextureWithDescriptor:td];
        id<MTLCommandBuffer> cb = [[dev newCommandQueue] commandBuffer];
        id enc = [cb renderCommandEncoderWithDescriptor:rp];
        Class ec = object_getClass(enc), dc = object_getClass(dev);
        [enc endEncoding];

        o_setPSO   = swap(ec, @selector(setRenderPipelineState:), (IMP)h_setPSO);
        o_setVB    = swap(ec, @selector(setVertexBuffer:offset:atIndex:), (IMP)h_setVB);
        o_setVBOff = swap(ec, @selector(setVertexBufferOffset:atIndex:), (IMP)h_setVBOff);
        o_setVBs   = swap(ec, @selector(setVertexBuffers:offsets:withRange:), (IMP)h_setVBs);
        o_draw     = swap(ec, @selector(drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:instanceCount:baseVertex:baseInstance:), (IMP)h_draw);
        o_newPSO   = swap(dc, @selector(newRenderPipelineStateWithDescriptor:error:), (IMP)h_newPSO);
        o_newPSOrefl = swap(dc, @selector(newRenderPipelineStateWithDescriptor:options:reflection:error:), (IMP)h_newPSOrefl);
        o_newPSOasync = swap(dc, @selector(newRenderPipelineStateWithDescriptor:completionHandler:), (IMP)h_newPSOasync);
        o_newPSOasyncRefl = swap(dc, @selector(newRenderPipelineStateWithDescriptor:options:completionHandler:), (IMP)h_newPSOasyncRefl);
        Class cbc = object_getClass(cb);
        Ivar iv1 = class_getInstanceVariable(cbc, "_commandCurrentStorage"), iv2 = class_getInstanceVariable(cbc, "_currentChunk");
        if (iv1 && iv2 && class_getInstanceMethod(cbc, @selector(splitWithNewSegment:))) {
            gStorageOff = ivar_getOffset(iv1); gChunkOff = ivar_getOffset(iv2);
            o_split = swap(cbc, @selector(splitWithNewSegment:), (IMP)h_split);
            logf_("MBGPUFix: crash guard on %s (storage@%td chunk@%td)\n", class_getName(cbc), gStorageOff, gChunkOff);
        }
        logf_("MBGPUFix: active in pid %d (%s), encoder %s, device %s\n", getpid(), getprogname(), class_getName(ec), class_getName(dc));
    }
}
