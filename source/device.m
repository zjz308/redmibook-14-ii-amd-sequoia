#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#import <unistd.h>
static const AudioObjectID sys=kAudioObjectSystemObject;
static const AudioObjectPropertyAddress getDefault={kAudioHardwarePropertyDefaultInputDevice,kAudioObjectPropertyScopeGlobal,0};
static const AudioObjectPropertyAddress getList={kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal,0};
static NSString *stringKey(AudioObjectID dev,AudioObjectPropertySelector key) {
 CFStringRef x=NULL; UInt32 n=sizeof(x);
 AudioObjectPropertyAddress a={key,kAudioObjectPropertyScopeGlobal,0};
 if (AudioObjectGetPropertyData(dev,&a,0,NULL,&n,&x)) return @"";
 return CFBridgingRelease(x) ?: @"";
}
static AudioObjectID readDefault(void){
 AudioObjectID idn=0;UInt32 n=sizeof(idn);
 if(AudioObjectGetPropertyData(sys,&getDefault,0,NULL,&n,&idn))return 0;
 return idn;
}
int main(int argc,const char **argv){@autoreleasepool {
 AudioObjectID cur=readDefault(),amd=0,builtin=0; UInt32 n=0;
 if(AudioObjectGetPropertyDataSize(sys,&getList,0,NULL,&n)||!n||n>65536)return 2;
 NSMutableData *data=[NSMutableData dataWithLength:n];
 if(AudioObjectGetPropertyData(sys,&getList,0,NULL,&n,data.mutableBytes))return 2;
 const AudioObjectID *list=data.bytes;
 NSMutableArray *items=[NSMutableArray array];
 for (UInt32 j=0;j<n/sizeof(AudioObjectID);j++) {
  const AudioObjectID did=list[j];
  AudioObjectPropertyAddress a={kAudioDevicePropertyStreams,kAudioObjectPropertyScopeInput,0};
  UInt32 size=0;
  if(AudioObjectGetPropertyDataSize(did,&a,0,NULL,&size)||!size)continue;
  NSString *name=stringKey(did,kAudioObjectPropertyName);
  NSString *uid=stringKey(did,kAudioDevicePropertyDeviceUID);
  NSString *mfg=stringKey(did,kAudioObjectPropertyManufacturer);
  if([name isEqual:@"AMD Digital Microphone (Continuity Generic)"] || ([name hasPrefix:@"AMDMic Continuity Generic"] && [mfg isEqual:@"AMD"])) amd=did;
  if([uid isEqual:@"AppleHDAEngineInput:0,6,0,1,0:1"] || [uid isEqual:@"BuiltInMicrophoneDevice"]) builtin=did;
  [items addObject:@{@"id":@(did),@"name":name,@"uid":uid,@"manufacturer":mfg}];
 }
 NSString *op=argc>1?[NSString stringWithUTF8String:argv[1]]:@"list";
 AudioObjectID target=0;
 if([op isEqual:@"select"]) { if(!amd)return 3;target=amd; }
 else if([op isEqual:@"restore"] && amd&&cur==amd&&builtin) target=builtin;
 else if(![op isEqual:@"list"]&&![op isEqual:@"restore"])return 2;
 if(target&&target!=cur) {
    if(AudioObjectSetPropertyData(sys,&getDefault,0,NULL,sizeof(target),&target))return 4;
    for(int i=0;i<30&&readDefault()!=target;i++)usleep(100000);
    if (readDefault()!=target)return 5;
 }
 NSDictionary *info=@{@"default":@(readDefault()),@"before":@(cur),@"amd":@(amd),@"builtin":@(builtin),@"inputs":items};
 NSData *json=[NSJSONSerialization dataWithJSONObject:info options:0 error:nil];
 fwrite(json.bytes,1,json.length,stdout);puts("");return 0;
}}
