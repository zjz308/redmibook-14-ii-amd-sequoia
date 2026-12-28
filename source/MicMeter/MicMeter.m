#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#import "Metrics.h"

static AudioDeviceID defaultInput(void) {
    AudioDeviceID dev = kAudioObjectUnknown;
    UInt32 size = sizeof dev;
    AudioObjectPropertyAddress address = {
        kAudioHardwarePropertyDefaultInputDevice,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, NULL, &size, &dev))
        return kAudioObjectUnknown;
    return dev;
}

static NSString *inputName(AudioDeviceID dev) {
    if (!dev) return @"";
    CFStringRef name = NULL;
    UInt32 size = sizeof name;
    AudioObjectPropertyAddress address = {
        kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain
    };
    if (AudioObjectGetPropertyData(dev, &address, 0, NULL, &size, &name)) return @"";
    return CFBridgingRelease(name) ?: @"";
}

static BOOL includesInput(AudioDeviceID aggregate,AudioDeviceID dev) {
    if(aggregate==dev) return YES;
    AudioObjectPropertyAddress address={kAudioAggregateDevicePropertyActiveSubDeviceList,
        kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    UInt32 size=0;
    if(AudioObjectGetPropertyDataSize(aggregate,&address,0,NULL,&size)==0 && size && size < 32768) {
        NSMutableData *list=[NSMutableData dataWithLength:size];
        if(AudioObjectGetPropertyData(aggregate,&address,0,NULL,&size,list.mutableBytes)==0) {
            const AudioDeviceID *members=list.bytes;
            for(UInt32 i=0;i<size/sizeof(AudioDeviceID);i++) {
                if(members[i]==dev || [inputName(members[i]) isEqual:inputName(dev)]) return YES;
            }
        }
    }
    return NO;
}

static NSString *dbfs(double x) {
    return x > 0 ? [NSString stringWithFormat:@"%.1f dBFS", 20.0 * log10(x)] : @"−∞ dBFS";
}

@interface SignalState : NSObject {
@public
    Metrics meter;
}
@end
@implementation SignalState
@end

@interface MeterView : NSView
@property double signal;
@end
@implementation MeterView
- (void)drawRect:(NSRect)rect {
    const NSInteger n = 48;
    const CGFloat gap = 3;
    CGFloat width = (self.bounds.size.width + gap) / n - gap;
    double level = _signal > 0 ? fmin(1, fmax(0, 1 + 20*log10(_signal)/72)) : 0;
    for (NSInteger i = 0; i < n; ++i) {
        NSColor *ink = i < n*level ? (i >= 46 ? NSColor.systemOrangeColor : NSColor.systemTealColor)
                                  : [NSColor.secondaryLabelColor colorWithAlphaComponent:0.18];
        [ink setFill];
        NSRect bar = NSMakeRect(i*(width+gap), 0, width, NSHeight(self.bounds));
        [[NSBezierPath bezierPathWithRoundedRect:bar xRadius:2 yRadius:2] fill];
    }
}
@end

@interface MeterApp : NSObject <NSApplicationDelegate, NSWindowDelegate> {
    NSWindow *_window;
    NSTextField *_deviceLabel, *_details, *_title, *_countdown, *_peakLabel, *_rmsLabel, *_footer;
    NSButton *_action;
    MeterView *_bars;
    AVAudioPlayer *_player;
    AVAudioEngine *_engine;
    AVAudioInputNode *_input;
    SignalState *_state;
    NSTimer *_timer;
    AudioDeviceID _device;
    NSString *_name;
    double _rate, _start;
    BOOL _auto, _busy, _tapAttached, _sent, _verifyRun;
}
@end
@implementation MeterApp
- (NSTextField *)label:(NSString *)text frame:(NSRect)frame size:(CGFloat)size bold:(BOOL)bold {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.font = [NSFont systemFontOfSize:size weight:bold ? NSFontWeightSemibold : NSFontWeightRegular];
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.maximumNumberOfLines = 1;
    if (!bold) label.textColor = NSColor.secondaryLabelColor;
    [_window.contentView addSubview:label];
    return label;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    _auto = [NSProcessInfo.processInfo.arguments containsObject:@"--auto"];
    _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,498,306)
                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
                  backing:NSBackingStoreBuffered defer:NO];
    _window.title = @"麦克风自检";
    _window.releasedWhenClosed = NO;
    _window.delegate = self;
    [_window center];
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(22,246,32,38)];
    icon.image = [[NSImage imageWithSystemSymbolName:@"mic.fill" accessibilityDescription:@"麦克风"]
                    imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:25
                      weight:NSFontWeightMedium]];
    icon.contentTintColor = NSColor.systemTealColor;
    [_window.contentView addSubview:icon];
    _deviceLabel = [self label:@"" frame:NSMakeRect(64,264,411,21) size:15 bold:YES];
    _details = [self label:@"" frame:NSMakeRect(64,243,411,19) size:12 bold:NO];
    _title = [self label:@"" frame:NSMakeRect(24,186,350,35) size:24 bold:YES];
    _countdown = [self label:@"" frame:NSMakeRect(369,190,105,26) size:18 bold:NO];
    _countdown.alignment = NSTextAlignmentRight;
    _countdown.font = [NSFont monospacedDigitSystemFontOfSize:18 weight:NSFontWeightMedium];
    _bars = [[MeterView alloc] initWithFrame:NSMakeRect(26,138,446,36)];
    [_window.contentView addSubview:_bars];
    NSArray<NSString *> *scale = @[@"−72",@"−54",@"−36",@"−18",@"0 dBFS"];
    for (int i=0; i<5; ++i) {
        CGFloat x = (i == 0) ? 24 : (i == 4 ? 413 : 26+(446*i/4.0)-30);
        NSTextField *t = [self label:scale[i] frame:NSMakeRect(x,114,61,17) size:11 bold:NO];
        t.alignment = i == 0 ? NSTextAlignmentLeft : (i == 4 ? NSTextAlignmentRight : NSTextAlignmentCenter);
    }
    _peakLabel = [self label:@"" frame:NSMakeRect(24,76,217,24) size:15 bold:YES];
    _rmsLabel = [self label:@"" frame:NSMakeRect(249,76,225,24) size:15 bold:YES];
    _footer = [self label:@"" frame:NSMakeRect(24,18,356,42) size:12 bold:NO];
    _footer.maximumNumberOfLines = 2;
    _footer.lineBreakMode = NSLineBreakByWordWrapping;
    _footer.cell.wraps = YES;
    _action = [NSButton buttonWithTitle:@"开始测试" target:self action:@selector(trigger:)];
    _action.frame = NSMakeRect(380,19,100,33);
    _action.keyEquivalent = @"\r";
    [_window.contentView addSubview:_action];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activate];
    [self prepare];
    if (_auto) [self begin];
}
- (void)prepare {
    _device = defaultInput();
    _name = inputName(_device);
    _deviceLabel.stringValue = _name.length ? _name : @"未找到输入设备";
    _details.stringValue = @"系统默认输入";
    _title.stringValue = @"准备好后，请说几句话";
    _countdown.stringValue = @"7.0 秒";
    _peakLabel.stringValue = @"原始峰值    —";
    _rmsLabel.stringValue = @"原始 RMS    —";
    _footer.stringValue = @"测试持续 7 秒，只计算音量，不保存录音。";
    _bars.signal = 0;
    [_bars setNeedsDisplay:YES];
}
- (void)trigger:(id)sender {
    if (_busy) [self finish:@"已取消测试。"];
    else [self begin];
}
- (void)begin {
    if (_busy) return;
    [self prepare];
    _rate = 0;
    _state = [SignalState new];
    _busy = YES;
    _action.title = @"停止";
    _title.stringValue = @"等待麦克风权限";
    if (!_device) { [self finish:@"没有默认输入设备。请连接麦克风后重试。"]; return; }
    AVAuthorizationStatus s = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (s == AVAuthorizationStatusNotDetermined) {
        SignalState *request = _state;
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted){
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_busy && self->_state == request) [self permission:granted];
            });
        }];
    } else [self permission:s == AVAuthorizationStatusAuthorized];
}
- (void)permission:(BOOL)granted {
    if (!granted) {
        [self finish:@"请在“系统设置 → 隐私与安全性 → 麦克风”中允许“麦克风自检”访问。"];
        return;
    }
    if (_device != defaultInput()) { [self finish:@"默认输入已切换，请重试。"]; return; }
    @try {
        _engine = [AVAudioEngine new];
        _input = _engine.inputNode;
        AVAudioFormat *fmt = [_input outputFormatForBus:0];
        _rate = fmt.sampleRate;
        if (!_input || !fmt.channelCount || !isfinite(_rate) || _rate < 1 || _rate > 1000000) {
            _rate = 0;
            [self finish:@"输入格式无效。请检查设备连接和音频 MIDI 设置。"]; return;
        }
        if (fmt.commonFormat != AVAudioPCMFormatFloat32) {
            [self finish:@"设备输入格式不受支持。"]; return;
        }
        SignalState *state = _state;
        state->meter.goal = (uint64_t)llround(7.0 * _rate);
        state->meter.channels = fmt.channelCount;
        state->meter.probe=[NSProcessInfo.processInfo.arguments containsObject:@"--probe"];
        _details.stringValue = [NSString stringWithFormat:@"系统默认输入  ·  %.0f Hz  ·  %u 声道", _rate, fmt.channelCount];
        _title.stringValue = @"现在请连续说几句话";
        if ([NSProcessInfo.processInfo.arguments containsObject:@"--voice-check"]) {
            _title.stringValue = @"先安静 2 秒，再说几句话";
        }
        if(state->meter.probe) {
            _title.stringValue=@"正在测试，请听两声提示音";
            NSString *p=[NSBundle.mainBundle pathForResource:@"probe" ofType:@"wav"];
            _player=[[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:p] error:nil];
            [_player prepareToPlay];
        }
        [_input installTapOnBus:0 bufferSize:1024 format:nil block:^(AVAudioPCMBuffer *buf, AVAudioTime *time){
            consume(&state->meter, buf.floatChannelData, buf.format.channelCount, buf.frameLength, buf.stride);
        }];
        _tapAttached = YES;
        [_engine prepare];
        NSError *err = nil;
        _start = NSProcessInfo.processInfo.systemUptime;
        if (![_engine startAndReturnError:&err]) {
            [self finish:[NSString stringWithFormat:@"无法启动输入设备（%ld）。请检查音频设置。", (long)err.code]];
            return;
        }
        if(state->meter.probe) {
            if (![_player play]) { [self finish:@"无法播放测试音。"]; return; }
        }
        _verifyRun=NO;
        AudioDeviceID seen = 0;
        UInt32 size = sizeof seen;
        if (_input.audioUnit && !AudioUnitGetProperty(_input.audioUnit, kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global, 0, &seen, &size) && seen && seen != _device) {
            _verifyRun=!includesInput(seen,_device);
            if(_auto) fprintf(stderr,"input %u, audio unit %u (%s), check running %d\n", _device, seen, inputName(seen).UTF8String, _verifyRun);
        }
        _timer = [NSTimer timerWithTimeInterval:0.05 target:self selector:@selector(step:) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    } @catch (NSException *e) {
        [self finish:@"音频引擎无法打开默认麦克风。请检查输入设备后重试。"];
    }
}
- (void)step:(NSTimer *)timer {
    Metrics *m = &_state->meter;
    uint64_t n = atomic_load(&m->frames);
    double elapsed = NSProcessInfo.processInfo.systemUptime - _start;
    if (atomic_load(&m->invalid)) { [self finish:@"采样期间输入格式发生变化，请重试。"]; return; }
    if (_device != defaultInput()) { [self finish:@"默认输入已切换，请重试。"]; return; }
    if (_verifyRun && elapsed > 0.75) {
        UInt32 running=0,size=sizeof running;
        AudioObjectPropertyAddress addr={kAudioDevicePropertyDeviceIsRunningSomewhere,
          kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
        if (AudioObjectGetPropertyData(_device,&addr,0,NULL,&size,&running) || !running) {
          [self finish:@"当前默认输入设备未在采集，请检查输入选项。"];return;
        }
        _verifyRun=NO;
    }
    if (n >= m->goal) {
        [self finish:atomic_load(&m->valid) ? @"" : @"没有收到有效的音频样本。"];
        return;
    }
    if (elapsed > 9.0 || (elapsed > 1 && !_engine.running)) {
        [self finish:@"音频输入中断，未取得完整的 7 秒数据。"]; return;
    }
    _countdown.stringValue = [NSString stringWithFormat:@"%.1f 秒", fmax(0.1, (m->goal-n)/_rate)];
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--voice-check"] && elapsed >= 2) {
        _title.stringValue = @"现在说几句话";
    }
    [self showLevels:NO];
}
- (void)showLevels:(BOOL)final {
    Metrics *m = &_state->meter;
    _peakLabel.stringValue = [@"原始峰值    " stringByAppendingString:dbfs(atomic_load(&m->peak))];
    _rmsLabel.stringValue = [@"原始 RMS    " stringByAppendingString:dbfs(rms(m))];
    _bars.signal = final ? atomic_load(&m->voicePeak) : atomic_load(&m->recentVoice);
    [_bars setNeedsDisplay:YES];
}
- (void)shutdownCapture {
    [_player stop];
    _player=nil;
    [_timer invalidate];
    _timer = nil;
    if (_tapAttached) {
        @try { [_input removeTapOnBus:0]; } @catch (NSException *e) {}
        _tapAttached = NO;
    }
    @try { [_engine stop]; } @catch (NSException *e) {}
    _engine = nil;
    _input = nil;
    _busy = NO;
}
- (void)finish:(NSString *)error {
    if (!_busy) return;
    [self shutdownCapture];
    Metrics *m = &_state->meter;
    double peak = atomic_load(&m->peak);
    uint64_t samples = atomic_load(&m->valid), nonzero = atomic_load(&m->nonzero);
    if (samples) [self showLevels:YES];
    _action.title = @"重新测试";
    _countdown.stringValue = error.length ? @"" : @"已完成";
    if (error.length) {
        _title.stringValue = @"测试未完成";
        _footer.stringValue = error;
    } else {
        _title.stringValue = !nonzero ? @"没有收到信号" : (peak < 0.001 ? @"输入信号极弱" : @"检测到输入信号");
        _footer.stringValue = !nonzero ? @"7 秒内所有样本均为零。请检查静音键和输入设备。" :
            @"电平条显示去除直流的峰值。说话时应明显高于安静时。";
    }
    if (_auto && !_sent) {
        _sent = YES;
        if(m->probe){
          for(int b=0;b<28;b++){
            fprintf(stderr,"%.2fs ",b/4.0);
            for(unsigned c=0;c<2 && c<m->channels;c++){
                double *v=m->levels[c][b]; double n=fmax(v[6],1);
                fprintf(stderr,"ch%d rms %.1f  920 %.1f  1460 %.1f peak %.1f | ",c,10*log10(v[0]/n+1e-16),20*log10(2*hypot(v[1],v[2])/n+1e-10),20*log10(2*hypot(v[3],v[4])/n+1e-10),20*log10(v[5]+1e-10));
            }
            fprintf(stderr,"\n");
          }
        }
        NSMutableArray *slices=[NSMutableArray array];
        for (unsigned i=0; i<28; ++i) {
            uint64_t count=m->timeSliceCount[i];
            if (!count) break;
            double mean=m->timeSliceSum[i]/count;
            double ac=sqrt(fmax(0,m->timeSliceEnergy[i]/count-mean*mean));
            [slices addObject:@{@"time":@(i*0.25), @"dc":@(mean), @"acRms":@(ac)}];
        }
        NSDictionary *summary = @{@"device":_name ?: @"", @"sampleRate":@(_rate), @"samples":@(samples),
            @"nonzero":@(nonzero), @"peak":@(peak), @"rms":@(rms(m)), @"clipped":@(atomic_load(&m->clipped)), @"levels":slices, @"error":error ?: @""};
        NSData *data = [NSJSONSerialization dataWithJSONObject:summary options:NSJSONWritingSortedKeys error:nil];
        fwrite(data.bytes, 1, data.length, stdout);
        fputc('\n',stdout);
        fflush(stdout);
        dispatch_async(dispatch_get_main_queue(), ^{ [NSApp terminate:nil]; });
    }
}
- (void)windowWillClose:(NSNotification *)note {
    if (_busy) [self finish:@"已取消测试。"];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return YES; }
- (void)applicationWillTerminate:(NSNotification *)note {
    if (_busy) [self finish:@"已取消测试。"];
}
@end

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) MeterApp *delegate = [MeterApp new];
        app.delegate = delegate;
        [app run];
        (void)delegate;
    }
    return 0;
}
