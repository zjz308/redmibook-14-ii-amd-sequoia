#import <AppKit/AppKit.h>
#import <IOBluetooth/IOBluetooth.h>
#import <os/log.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <unistd.h>

#include "WakePolicy.h"

extern int IOBluetoothPreferencesAvailable(void);
extern int IOBluetoothPreferenceGetControllerPowerState(void);
extern void IOBluetoothPreferenceSetControllerPowerState(int state);

static const unsigned kInitialWakeDelay = 8;
static const unsigned kConfirmFaultSeconds = 4;
static const double kOffRequestTimeout = 12.0;
static const double kOffSettleTime = 2.5;
static const unsigned kOnRequestTimeout = 15;
static const double kSpeakerSettle = 2.0;

static os_log_t logHandle;
static void note(const char *message) {
    os_log_with_type(logHandle, OS_LOG_TYPE_DEFAULT, "%{public}s", message);
}

static void after(double seconds, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), block);
}

static bool consoleUser(void) {
    struct stat console;
    return getuid() != 0 && stat("/dev/console", &console) == 0 && console.st_uid == getuid();
}

static int powerPreference(void) {
    return IOBluetoothPreferencesAvailable() ? IOBluetoothPreferenceGetControllerPowerState() : -1;
}

static bool controllerOn(void) {
    IOBluetoothHostController *controller = [IOBluetoothHostController defaultController];
    return controller && controller.powerState == 1;
}

static uint64_t kernelWakeID(void) {
    struct timeval time = {0};
    size_t bytes = sizeof(time);
    if (sysctlbyname("kern.waketime", &time, &bytes, NULL, 0) != 0 || time.tv_sec <= 0)
        return 0;
    return (uint64_t)time.tv_sec * 1000000 + (uint64_t)time.tv_usec;
}

@interface WakeRecovery : NSObject
- (void)start;
- (void)stop;
@end

@implementation WakeRecovery {
    RB14WakeState _wake;
    uint64_t _recoveryWake;
    uint64_t _recoveryGeneration;
    bool _stopping;
    bool _switchPending;
    IOBluetoothDevice *_speakerInFlight;
    unsigned _speakerSerial;
    NSArray *_observers;
}

- (void)start {
    _wake.lastWake = kernelWakeID();
    NSNotificationCenter *notifications = NSWorkspace.sharedWorkspace.notificationCenter;
    NSOperationQueue *queue = NSOperationQueue.mainQueue;
    __weak WakeRecovery *weakSelf = self;
    id sleep = [notifications addObserverForName:NSWorkspaceWillSleepNotification
                                        object:nil queue:queue
                                    usingBlock:^(__unused NSNotification *n) { [weakSelf willSleep]; }];
    id wake = [notifications addObserverForName:NSWorkspaceDidWakeNotification
                                       object:nil queue:queue
                                   usingBlock:^(__unused NSNotification *n) { [weakSelf didWake]; }];
    _observers = @[sleep, wake];
    int power = powerPreference();
    os_log(logHandle, "运行中。蓝牙电源状态 %{public}d", power);
}

- (void)stop {
    if (_stopping) return;
    _stopping = true;
    _wake.generation++;
    NSNotificationCenter *notifications = NSWorkspace.sharedWorkspace.notificationCenter;
    for (id observer in _observers) [notifications removeObserver:observer];
    _observers = nil;
    if (_switchPending) {
        note("收到停止请求，完成已经开始的蓝牙恢复后退出。");
    } else {
        note("已停止。");
        exit(0);
    }
}

- (void)willSleep {
    if (_stopping || _wake.sleeping) return;
    RB14BeginSleep(&_wake, !_switchPending && consoleUser() && powerPreference() == 1);
    note(_wake.armed ? "睡眠开始，蓝牙开启，下次唤醒时检查。" :
                      "睡眠开始，本次未登记蓝牙恢复。");
}

- (void)didWake {
    if (_stopping) return;
    uint64_t wake = kernelWakeID();
    if (!RB14BeginWake(&_wake, wake)) return;
    uint64_t generation = _wake.generation;
    note("收到唤醒通知，等待八秒后检查。");
    after(kInitialWakeDelay, ^{ [self confirmFaultAtWake:wake
                                          generation:generation entry:0 samples:0]; });
}

- (bool)validWake:(uint64_t)wake generation:(uint64_t)generation {
    return !_stopping && !_switchPending && kernelWakeID() == wake &&
           RB14IsCurrentWake(_wake, generation, wake, consoleUser(), powerPreference() == 1);
}

- (void)confirmFaultAtWake:(uint64_t)wake generation:(uint64_t)generation
                    entry:(uint64_t)entry samples:(unsigned)samples {
    if (![self validWake:wake generation:generation]) {
        note("检查跳过，系统状态或蓝牙开关已变化。");
        return;
    }
    RB14RegistryState state = RB14ReadBluetoothRegistry();
    if (!RB14ShouldRecover(state, powerPreference() == 1, controllerOn()) ||
        (entry && state.entry != entry)) {
        os_log(logHandle, "检查结束，已接管 %{public}u/%{public}u 个接口，本次跳过关开。",
               state.clients, state.interfaces);
        return;
    }
    if (samples == kConfirmFaultSeconds) {
        // A didWake event is consumed at most once. Recheck after every one-second sample.
        _recoveryWake = wake;
        _recoveryGeneration = generation;
        _switchPending = true;
        note("两个蓝牙接口持续无人接管，执行一次关开。");
        IOBluetoothPreferenceSetControllerPowerState(0);
        [self waitForOffUntil:NSProcessInfo.processInfo.systemUptime + kOffRequestTimeout];
        return;
    }
    if (samples == 0) note("检测到 0/2，持续观察四秒。");
    after(1.0, ^{ [self confirmFaultAtWake:wake generation:generation
                                       entry:state.entry samples:samples + 1]; });
}

// Always send the finishing power-on request if this process issued power-off.
// When a sleep/stop arrives mid-operation, finish only that single transition.
- (void)waitForOffUntil:(double)deadline {
    if (powerPreference() == 0 || NSProcessInfo.processInfo.systemUptime >= deadline) {
        after(kOffSettleTime, ^{
            IOBluetoothPreferenceSetControllerPowerState(1);
            [self verifyOnWithSecondsLeft:kOnRequestTimeout];
        });
    } else {
        after(0.25, ^{ [self waitForOffUntil:deadline]; });
    }
}

- (void)verifyOnWithSecondsLeft:(unsigned)seconds {
    bool enabled = powerPreference() == 1;
    bool host = controllerOn();
    bool currentWake = kernelWakeID() == _recoveryWake &&
                       RB14IsCurrentWake(_wake, _recoveryGeneration, _recoveryWake,
                                         consoleUser(), enabled);
    if ((_stopping || !currentWake) && enabled && host) {
        note("蓝牙已回到开启状态，结束本次恢复。");
        _switchPending = false;
        if (_stopping) exit(0);
        return;
    }
    if (!_stopping && currentWake && RB14Healthy(RB14ReadBluetoothRegistry(), enabled, host)) {
        _switchPending = false;
        note("蓝牙服务重新接管两个接口。");
        uint64_t generation = _recoveryGeneration;
        uint64_t wake = _recoveryWake;
        after(kSpeakerSettle, ^{ [self reconnectSpeakerAtWake:wake generation:generation]; });
        return;
    }
    if (seconds == 0) {
        note("未在等待期内确认恢复，本次检查结束。");
        _switchPending = false;
        if (_stopping) exit(0);
    } else {
        after(1.0, ^{ [self verifyOnWithSecondsLeft:seconds - 1]; });
    }
}

- (void)reconnectSpeakerAtWake:(uint64_t)wake generation:(uint64_t)generation {
    if (![self validWake:wake generation:generation] || _speakerInFlight ||
        !RB14Healthy(RB14ReadBluetoothRegistry(), powerPreference() == 1, controllerOn())) return;

    IOBluetoothDevice *speaker = nil;
    for (IOBluetoothDevice *device in [IOBluetoothDevice pairedDevices]) {
        NSString *name = [device.name stringByTrimmingCharactersInSet:
                          NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!device.isPaired || ![name isEqualToString:@"EDIFIER R1700BT+"]) continue;
        if (speaker) {
            note("有多个同名漫步者配对记录，跳过重连。");
            return;
        }
        speaker = device;
    }
    if (!speaker) {
        note("未找到已配对的漫步者音箱。");
        return;
    }
    if (speaker.isConnected) {
        note("漫步者音箱已连接，跳过重连请求。");
        return;
    }
    if (![self validWake:wake generation:generation] || !speaker.isPaired) return;
    note("尝试重连已配对的漫步者音箱一次。");
    _speakerInFlight = speaker;
    unsigned serial = ++_speakerSerial;
    // A page timeout of 0x2000 slots is 5.12 seconds. The delegate reports the
    // actual connection result, separately from the initial request status.
    IOReturn request = [speaker openConnection:self withPageTimeout:0x2000 authenticationRequired:NO];
    if (request != kIOReturnSuccess) {
        _speakerInFlight = nil;
        os_log(logHandle, "音箱重连请求返回 %{public}#x。", (unsigned int)request);
        return;
    }
    after(9.0, ^{
        if (self->_speakerSerial == serial && self->_speakerInFlight) {
            self->_speakerInFlight = nil;
            note("音箱未在等待期内报告重连完成。");
        }
    });
}

- (void)connectionComplete:(IOBluetoothDevice *)device status:(IOReturn)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        IOBluetoothDevice *pending = self->_speakerInFlight;
        if (!pending || (device != pending && ![device.addressString isEqualToString:pending.addressString]))
            return;
        self->_speakerInFlight = nil;
        if (status == kIOReturnSuccess && device.isConnected) {
            note("漫步者音箱重连完成。");
        } else {
            os_log(logHandle, "音箱未重连，系统返回 %{public}#x。", (unsigned int)status);
        }
    });
}
@end

static int selfTest(void) {
    RB14WakeState wake = {.lastWake = 100};
    RB14RegistryState stuck = {.entry = 42, .interfaces = 2, .ready = true, .seenByBluetoothd = true};
    RB14RegistryState good = stuck;
    good.clients = good.claimedInterfaces = good.idlePolicyInterfaces = 2;
    if (RB14BeginWake(&wake, 100) || RB14BeginWake(&wake, 101)) return 1;
    RB14BeginSleep(&wake, false);
    if (RB14BeginWake(&wake, 102)) return 2;
    RB14BeginSleep(&wake, true);
    RB14BeginSleep(&wake, false);
    if (!RB14BeginWake(&wake, 103) || RB14BeginWake(&wake, 103)) return 3;
    uint64_t generation = wake.generation;
    if (!RB14IsCurrentWake(wake, generation, 103, true, true) ||
        RB14IsCurrentWake(wake, generation, 103, false, true) ||
        RB14IsCurrentWake(wake, generation, 103, true, false) ||
        RB14IsCurrentWake(wake, generation, 104, true, true)) return 4;
    if (!RB14ShouldRecover(stuck, true, true) || RB14ShouldRecover(good, true, true) ||
        RB14ShouldRecover(stuck, false, true) || RB14ShouldRecover(stuck, true, false) ||
        !RB14Healthy(good, true, true) || RB14Healthy(stuck, true, true)) return 5;
    stuck.clients = 1;
    if (RB14ShouldRecover(stuck, true, true)) return 6;
    stuck.clients = 0;
    stuck.claimedInterfaces = 1;
    if (RB14ShouldRecover(stuck, true, true)) return 6;
    RB14BeginSleep(&wake, true);
    if (RB14IsCurrentWake(wake, generation, 103, true, true)) return 7;
    puts("通过。正常蓝牙、主动关闭、重复通知、接口占用、过期唤醒及已知故障均按预期处理。");
    return 0;
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc == 2 && strcmp(argv[1], "--self-test") == 0) return selfTest();
        if (argc == 2 && strcmp(argv[1], "--status") == 0) {
            RB14RegistryState state = RB14ReadBluetoothRegistry();
            printf("蓝牙开关 %d，固件就绪 %d，蓝牙服务已接管 %u/%u 个接口。\n",
                   powerPreference(), state.ready, state.clients, state.interfaces);
            return 0;
        }
        if (argc != 1 || getuid() == 0 ||
            NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 15) return 0;
        logHandle = os_log_create("local.rb14.BluetoothWakeRecovery", "Recovery");
        WakeRecovery *service = [WakeRecovery new];
        struct sigaction ignore = {0};
        ignore.sa_handler = SIG_IGN;
        sigaction(SIGTERM, &ignore, NULL);
        dispatch_source_t termination = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0,
                                                                dispatch_get_main_queue());
        if (!termination) return 1;
        dispatch_source_set_event_handler(termination, ^{ [service stop]; });
        dispatch_resume(termination);
        [service start];
        [[NSRunLoop mainRunLoop] run];
        // Keep the signal observer alive for the duration of the run loop.
        dispatch_source_cancel(termination);
    }
    return 0;
}
