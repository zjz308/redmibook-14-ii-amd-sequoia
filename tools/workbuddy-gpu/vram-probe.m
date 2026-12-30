#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOKit/IOKitLib.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <unistd.h>

// Bounded data transfer only. Never submit a render pipeline or touch the display.
static const NSUInteger M=1048576, P=4096;
static NSDictionary *sample(void) {
    io_iterator_t it=0;
    if(IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOAccelerator"),&it))return @{};
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    io_service_t service;
    while((service=IOIteratorNext(it))) {
        NSDictionary *data=CFBridgingRelease(IORegistryEntryCreateCFProperty(service,CFSTR("PerformanceStatistics"),kCFAllocatorDefault,0));
        IOObjectRelease(service);
        if(!data[@"recoveryCount"]||!data[@"vramFreeBytes"])continue;
        for(NSString *key in @[@"recoveryCount",@"vramFreeBytes",@"inUseVidMemoryBytes",@"orphanedReusableVidMemoryBytes",@"gartUsedBytes",@"vramEvictionWaitTime"])
            if(data[key]) result[key]=data[key];
        break;
    }
    IOObjectRelease(it);
    return result;
}
static void emit(NSDictionary *data) {
    NSData *json=[NSJSONSerialization dataWithJSONObject:data options:0 error:NULL];
    fwrite(json.bytes,1,json.length,stdout); putchar('\n'); fflush(stdout);
}
static int trial(id<MTLDevice>d,id<MTLCommandQueue>q,NSUInteger n,BOOL priv,uint8_t mark) {
    NSDictionary *before=sample();
    if(!before[@"recoveryCount"] || [before[@"recoveryCount"] longLongValue]!=0 ||
       [before[@"vramFreeBytes"] longLongValue]+[before[@"orphanedReusableVidMemoryBytes"] longLongValue]<(long long)(n+48*M)){
        emit(@{@"paused":@"no counters, recent recovery or insufficient headroom",@"before":before});return 4;
    }
    NSUInteger blocks=(n+M-1)/M;
    id<MTLBuffer>out=[d newBufferWithLength:blocks*2*P options:MTLResourceStorageModeShared];
    if(!out || !out.contents)return 5;
    memset(out.contents,0,blocks*2*P);
    uint64_t tid=0;pthread_threadid_np(NULL,&tid);
    uint64_t t0=mach_absolute_time();
    id<MTLBuffer>b=[d newBufferWithLength:n options:(priv?MTLResourceStorageModePrivate:MTLResourceStorageModeShared)];
    if(!b || b.length!=n) {emit(@{@"failed":@"newBuffer",@"size":@(n),@"private":@(priv)});return 6;}
    id<MTLCommandBuffer>c=[q commandBuffer];
    id<MTLBlitCommandEncoder>e=[c blitCommandEncoder];
    if(!c||!e)return 7;
    [e fillBuffer:b range:NSMakeRange(0,n) value:mark];
    for(NSUInteger i=0;i<blocks;++i){
        for(NSUInteger j=0;j<2;++j){
            NSUInteger off=j==0?i*M:MIN(n,(i+1)*M)-P;
            [e copyFromBuffer:b sourceOffset:off toBuffer:out destinationOffset:(2*i+j)*P size:P];
        }
    }
    [e endEncoding];[c commit];[c waitUntilCompleted];
    uint64_t t1=mach_absolute_time();
    NSDictionary *after=sample();
    NSUInteger wrong=0;
    for(NSUInteger i=0;i<blocks*2*P;++i)wrong+=((uint8_t *)out.contents)[i]!=mark;
    BOOL ok=(wrong==0 && c.status==MTLCommandBufferStatusCompleted && after[@"recoveryCount"] && [after[@"recoveryCount"] longLongValue]==0);
    emit(@{@"tid":@(tid),@"mode":priv?@"private":@"shared",@"bytes":@(n),@"before":before,@"after":after,@"start":@(t0),@"end":@(t1),
           @"sampleBytes":@(blocks*2*P),@"wrong":@(wrong),@"completed":@(c.status==MTLCommandBufferStatusCompleted),@"ok":@(ok)});
    return ok?0:8;
}
int main(void) {
    @autoreleasepool {
        alarm(25);
        id<MTLDevice>d=MTLCreateSystemDefaultDevice();
        id<MTLCommandQueue>q=[d newCommandQueue];
        if(!q || ![d.name containsString:@"Renoir"] || d.recommendedMaxWorkingSetSize!=512*M)return 3;
        mach_timebase_info_data_t base;mach_timebase_info(&base);
        emit(@{@"gpu":d.name,@"budget":@(d.recommendedMaxWorkingSetSize),@"maxBuffer":@(d.maxBufferLength),@"unified":@(d.hasUnifiedMemory),@"numer":@(base.numer),@"denom":@(base.denom)});
        NSUInteger lengths[]={16*M,32*M,66387968};
        for(int i=0;i<3;++i)for(int j=0;j<2;++j) {
            @autoreleasepool { int rc=trial(d,q,lengths[i],j,(uint8_t)(0x71+i*2+j));if(rc)return rc; }
            usleep(600000);
        }
        return 0;
    }
}
