#import <CoreBluetooth/CoreBluetooth.h>
#import <CoreHaptics/CoreHaptics.h>
#import <Foundation/Foundation.h>
#import <GameController/GameController.h>
#import <os/lock.h>

#include <atomic>
#include <cassert>
#include <iostream>
#include <thread>
#include <vector>

#import "NSOGC/NSOGCController.h"
#import "NSOGC/NSOGCManager.h"
#import "SunPadControllerRumble.h"
#import "SunPadInputMixer.h"
#import "SunPadNSOGCBridge.h"

extern "C" bool SunPadNSOGCSetRumble(bool enabled);

@interface FakeNSOGCController : NSObject
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy, nullable) NSOGCInputHandler inputHandler;
@property(nonatomic, readonly) NSUInteger rumbleOnCount;
@property(nonatomic, readonly) NSUInteger rumbleOffCount;
@property(nonatomic, readonly) BOOL lastRumbleValue;
@end

@implementation FakeNSOGCController {
    os_unfair_lock _lock;
    NSUInteger _rumbleOnCount;
    NSUInteger _rumbleOffCount;
    BOOL _lastRumbleValue;
}

- (instancetype)initWithName:(NSString *)name {
    if ((self = [super init])) {
        _lock = OS_UNFAIR_LOCK_INIT;
        _name = [name copy];
    }
    return self;
}

- (void)setRumble:(BOOL)on {
    os_unfair_lock_lock(&_lock);
    _lastRumbleValue = on;
    if (on)
        ++_rumbleOnCount;
    else
        ++_rumbleOffCount;
    os_unfair_lock_unlock(&_lock);
}

- (NSUInteger)rumbleOnCount {
    os_unfair_lock_lock(&_lock);
    NSUInteger count = _rumbleOnCount;
    os_unfair_lock_unlock(&_lock);
    return count;
}

- (NSUInteger)rumbleOffCount {
    os_unfair_lock_lock(&_lock);
    NSUInteger count = _rumbleOffCount;
    os_unfair_lock_unlock(&_lock);
    return count;
}

- (BOOL)lastRumbleValue {
    os_unfair_lock_lock(&_lock);
    BOOL value = _lastRumbleValue;
    os_unfair_lock_unlock(&_lock);
    return value;
}

@end

@interface FakeHapticsPlayer : NSObject
@property(nonatomic, readonly) NSUInteger starts;
@property(nonatomic, readonly) NSUInteger stops;
@end

@implementation FakeHapticsPlayer {
    std::atomic<NSUInteger> _starts;
    std::atomic<NSUInteger> _stops;
}
- (BOOL)startAtTime:(NSTimeInterval)time error:(NSError **)error {
    (void)time;
    (void)error;
    _starts.fetch_add(1, std::memory_order_relaxed);
    return YES;
}
- (BOOL)stopAtTime:(NSTimeInterval)time error:(NSError **)error {
    (void)time;
    (void)error;
    _stops.fetch_add(1, std::memory_order_relaxed);
    return YES;
}
- (NSUInteger)starts { return _starts.load(std::memory_order_relaxed); }
- (NSUInteger)stops { return _stops.load(std::memory_order_relaxed); }
@end

@interface FakeHapticsEngine : NSObject
@property BOOL playsHapticsOnly;
@property(copy) void (^stoppedHandler)(CHHapticEngineStoppedReason);
@property(copy) void (^resetHandler)(void);
@property(strong) FakeHapticsPlayer *player;
@end

@implementation FakeHapticsEngine
- (BOOL)startAndReturnError:(NSError **)error {
    (void)error;
    return YES;
}
- (id)createPlayerWithPattern:(CHHapticPattern *)pattern error:(NSError **)error {
    (void)pattern;
    (void)error;
    return _player;
}
- (void)stopWithCompletionHandler:(void (^)(NSError *))handler {
    if (handler != nil)
        handler(nil);
}
@end

@interface FakeGCController : NSObject
@property(strong) FakeHapticsEngine *engine;
@end

@implementation FakeGCController
- (id)haptics { return self; }
- (NSString *)vendorName { return @"Fake GCController"; }
- (id)createEngineWithLocality:(GCHapticsLocality)locality {
    (void)locality;
    return _engine;
}
@end

@interface FakeEngineHost : NSObject
@property(nonatomic, readonly) NSUInteger publishedCount;
@property(nonatomic, readonly) uint16_t seenButtons;
- (void)markRunning;
- (void)publishInput:(SunPadInputState)input;
@end

@implementation FakeEngineHost {
    std::atomic<bool> _running;
    std::atomic<NSUInteger> _publishedCount;
    std::atomic<uint16_t> _seenButtons;
    uint32_t _enginePayload;
}

- (void)markRunning {
    _enginePayload = 0x53554E50u;
    _running.store(true, std::memory_order_release);
}

- (void)publishInput:(SunPadInputState)input {
    if (!_running.load(std::memory_order_acquire))
        return;
    assert(_enginePayload == 0x53554E50u);
    _publishedCount.fetch_add(1, std::memory_order_relaxed);
    _seenButtons.fetch_or(input.buttons, std::memory_order_relaxed);
}

- (NSUInteger)publishedCount {
    return _publishedCount.load(std::memory_order_relaxed);
}

- (uint16_t)seenButtons {
    return _seenButtons.load(std::memory_order_relaxed);
}

@end

@interface TestInputPipeline : NSObject
- (void)setActiveHost:(nullable FakeEngineHost *)host;
- (void)start;
- (void)publishInputSoon;
- (void)drain;
@end

@implementation TestInputPipeline {
    os_unfair_lock _lock;
    FakeEngineHost *_host;
    dispatch_queue_t _inputQueue;
    std::atomic<bool> _pending;
}

- (instancetype)init {
    if ((self = [super init])) {
        _lock = OS_UNFAIR_LOCK_INIT;
    }
    return self;
}

- (void)start {
    dispatch_queue_t queue = dispatch_queue_create(
        "sunpad.input.test",
        dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));
    os_unfair_lock_lock(&_lock);
    _inputQueue = queue;
    os_unfair_lock_unlock(&_lock);
}

- (nullable FakeEngineHost *)activeHost {
    os_unfair_lock_lock(&_lock);
    FakeEngineHost *host = _host;
    os_unfair_lock_unlock(&_lock);
    return host;
}

- (void)setActiveHost:(nullable FakeEngineHost *)host {
    os_unfair_lock_lock(&_lock);
    FakeEngineHost *previous = _host;
    _host = host;
    os_unfair_lock_unlock(&_lock);
    (void)previous;
}

- (nullable dispatch_queue_t)inputQueue {
    os_unfair_lock_lock(&_lock);
    dispatch_queue_t queue = _inputQueue;
    os_unfair_lock_unlock(&_lock);
    return queue;
}

- (void)publishMergedInput {
    SunPadInputState merged = [[SunPadInputMixer sharedMixer] consumeMergedState];
    [[self activeHost] publishInput:merged];
}

- (void)publishInputSoon {
    dispatch_queue_t queue = [self inputQueue];
    if (queue == nil || _pending.exchange(true, std::memory_order_acq_rel))
        return;
    __weak TestInputPipeline *weakSelf = self;
    dispatch_async(queue, ^{
        TestInputPipeline *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_pending.store(false, std::memory_order_release);
        [strongSelf publishMergedInput];
    });
}

- (void)drain {
    dispatch_queue_t queue = [self inputQueue];
    if (queue != nil)
        dispatch_sync(queue, ^{});
}

@end

static void DrainRumbleQueue(SunPadControllerRumble *rumble) {
    dispatch_queue_t queue = [rumble valueForKey:@"queue"];
    dispatch_sync(queue, ^{});
}

static void TestNSOGCRumbleRoutingAndFallback(void) {
    SunPadControllerRumble *rumble = [SunPadControllerRumble sharedRumble];
    FakeGCController *gc = [FakeGCController new];
    gc.engine = [FakeHapticsEngine new];
    gc.engine.player = [FakeHapticsPlayer new];
    [rumble useController:(id)gc];
    DrainRumbleQueue(rumble);
    rumble.allowed = YES;

    // Without an NSO controller connected, SunPadSetRumble falls back to Core Haptics.
    assert(!SunPadNSOGCSetRumble(true));
    assert(SunPadSetRumble(true));
    DrainRumbleQueue(rumble);
    assert(gc.engine.player.starts == 1);
    assert(SunPadSetRumble(false));
    DrainRumbleQueue(rumble);
    assert(gc.engine.player.stops == 1);

    // Connect an NSO GameCube controller: rumble routes to it instead of Core Haptics.
    SunPadNSOGCBridge *bridge = [SunPadNSOGCBridge sharedBridge];
    id<NSOGCManagerDelegate> delegate = (id<NSOGCManagerDelegate>)bridge;
    FakeNSOGCController *nsoA = [[FakeNSOGCController alloc] initWithName:@"NSO GC A"];
    [delegate manager:(id)NSOGCManager.sharedManager didConnectController:(id)nsoA];
    assert(bridge.controllerConnected);

    assert(SunPadSetRumble(true));
    assert(SunPadSetRumble(true));  // deduplicated
    DrainRumbleQueue(rumble);
    assert(nsoA.rumbleOnCount == 1);
    assert(nsoA.rumbleOffCount == 0);
    assert(nsoA.lastRumbleValue == YES);
    assert(gc.engine.player.starts == 1);  // Core Haptics untouched

    // Turning Controller Rumble off in settings immediately stops active NSO rumble.
    rumble.allowed = NO;
    DrainRumbleQueue(rumble);
    assert(nsoA.rumbleOffCount == 1);
    assert(nsoA.lastRumbleValue == NO);

    // While disallowed, SunPadSetRumble(true) is still claimed by NSO without starting rumble.
    assert(SunPadSetRumble(true));
    assert(nsoA.rumbleOnCount == 1);
    assert(nsoA.lastRumbleValue == NO);

    // Re-enabling rumble and requesting on starts NSO rumble again.
    rumble.allowed = YES;
    assert(SunPadSetRumble(true));
    assert(nsoA.rumbleOnCount == 2);
    assert(nsoA.lastRumbleValue == YES);

    // Disconnecting while rumbling stops the old controller and restores Core Haptics fallback.
    [delegate manager:(id)NSOGCManager.sharedManager didDisconnectController:(id)nsoA];
    assert(!bridge.controllerConnected);
    assert(nsoA.rumbleOffCount == 2);
    assert(nsoA.lastRumbleValue == NO);
    assert(!SunPadNSOGCSetRumble(true));
    assert(SunPadSetRumble(true));
    DrainRumbleQueue(rumble);
    assert(gc.engine.player.starts == 2);
    assert(SunPadSetRumble(false));
    DrainRumbleQueue(rumble);

    // Connecting a second NSO controller resets deduplicated rumble state.
    FakeNSOGCController *nsoB = [[FakeNSOGCController alloc] initWithName:@"NSO GC B"];
    [delegate manager:(id)NSOGCManager.sharedManager didConnectController:(id)nsoB];
    assert(SunPadSetRumble(true));
    assert(nsoB.rumbleOnCount == 1);
    assert(nsoB.lastRumbleValue == YES);
    [delegate manager:(id)NSOGCManager.sharedManager didDisconnectController:(id)nsoB];
    assert(nsoB.rumbleOffCount == 1);

    [rumble useController:nil];
    rumble.allowed = NO;
    DrainRumbleQueue(rumble);
}

static void TestNSOGCRumbleConcurrency(void) {
    SunPadControllerRumble *rumble = [SunPadControllerRumble sharedRumble];
    SunPadNSOGCBridge *bridge = [SunPadNSOGCBridge sharedBridge];
    id<NSOGCManagerDelegate> delegate = (id<NSOGCManagerDelegate>)bridge;
    rumble.allowed = YES;

    std::atomic<bool> done{false};
    std::thread engineThread([&]() {
        for (int i = 0; i < 4000; ++i) {
            SunPadSetRumble((i & 1) == 0);
        }
        done.store(true, std::memory_order_release);
    });

    std::thread lifecycleThread([&]() {
        int iteration = 0;
        while (!done.load(std::memory_order_acquire) || iteration < 50) {
            @autoreleasepool {
                FakeNSOGCController *controller =
                    [[FakeNSOGCController alloc] initWithName:@"Concurrent NSO"];
                [delegate manager:(id)NSOGCManager.sharedManager didConnectController:(id)controller];
                rumble.allowed = (iteration % 3) != 0;
                [delegate manager:(id)NSOGCManager.sharedManager didDisconnectController:(id)controller];
            }
            ++iteration;
        }
    });

    engineThread.join();
    lifecycleThread.join();

    rumble.allowed = NO;
    assert(!bridge.controllerConnected);
    DrainRumbleQueue(rumble);
}

static void TestInputQueueHostAndRunningSafety(void) {
    TestInputPipeline *pipeline = [TestInputPipeline new];
    [pipeline start];
    [[SunPadInputMixer sharedMixer] clearInputFromTouch:YES];
    [[SunPadInputMixer sharedMixer] clearInputFromTouch:NO];

    FakeEngineHost *initialHost = [FakeEngineHost new];
    [pipeline setActiveHost:initialHost];
    [initialHost markRunning];

    std::atomic<bool> stop{false};
    std::vector<std::thread> producers;
    for (int t = 0; t < 2; ++t) {
        producers.emplace_back([&, t]() {
            for (int i = 0; i < 2000; ++i) {
                SunPadInputState state = {};
                state.connected = 1;
                state.buttons = (t == 0) ? SunPadButtonA : SunPadButtonB;
                state.stickX = (int8_t)((i % 200) - 100);
                [[SunPadInputMixer sharedMixer] setInputState:state fromTouch:(t == 0)];
                [pipeline publishInputSoon];
            }
        });
    }

    std::thread hostSwapper([&]() {
        for (int i = 0; i < 200; ++i) {
            @autoreleasepool {
                FakeEngineHost *next = [FakeEngineHost new];
                [pipeline setActiveHost:next];
                [next markRunning];
                if ((i % 7) == 0)
                    [pipeline setActiveHost:nil];
            }
        }
        FakeEngineHost *finalHost = [FakeEngineHost new];
        [finalHost markRunning];
        [pipeline setActiveHost:finalHost];
        stop.store(true, std::memory_order_release);
    });

    for (auto &producer : producers)
        producer.join();
    hostSwapper.join();

    // Final edge after swaps must reach the active running host.
    FakeEngineHost *finalHost = [FakeEngineHost new];
    [finalHost markRunning];
    [pipeline setActiveHost:finalHost];
    SunPadInputState finalState = {};
    finalState.connected = 1;
    finalState.buttons = SunPadButtonStart;
    [[SunPadInputMixer sharedMixer] setInputState:finalState fromTouch:NO];
    [pipeline publishInputSoon];
    [pipeline drain];

    assert(finalHost.publishedCount >= 1);
    assert((finalHost.seenButtons & SunPadButtonStart) != 0);

    [[SunPadInputMixer sharedMixer] clearInputFromTouch:YES];
    [[SunPadInputMixer sharedMixer] clearInputFromTouch:NO];
}

int main(void) {
    @autoreleasepool {
        TestNSOGCRumbleRoutingAndFallback();
        TestNSOGCRumbleConcurrency();
        TestInputQueueHostAndRunningSafety();
        std::cout << "SunPad NSO rumble and input queue safety tests passed\n";
    }
    return 0;
}
