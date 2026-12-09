#import <CoreHaptics/CoreHaptics.h>
#import <Foundation/Foundation.h>
#import <GameController/GameController.h>

#include <cassert>
#include <iostream>

#import "SunPadControllerRumble.h"

extern "C" bool SunPadSetRumble(bool enabled);

@interface TestRumblePlayer : NSObject
@property BOOL throwsOnStart;
@property BOOL throwsOnStop;
@property NSUInteger starts;
@property NSUInteger stops;
@end

@implementation TestRumblePlayer
- (BOOL)startAtTime:(NSTimeInterval)time error:(NSError **)error {
    ++_starts;
    if (_throwsOnStart)
        [NSException raise:NSInternalInconsistencyException format:@"Haptics engine stopped"];
    return YES;
}
- (BOOL)stopAtTime:(NSTimeInterval)time error:(NSError **)error {
    ++_stops;
    if (_throwsOnStop)
        [NSException raise:NSInternalInconsistencyException format:@"Haptics engine stopped"];
    return YES;
}
@end

@interface TestRumbleEngine : NSObject
@property BOOL playsHapticsOnly;
@property(copy) void (^stoppedHandler)(CHHapticEngineStoppedReason);
@property(copy) void (^resetHandler)(void);
@property(strong) TestRumblePlayer *player;
@property BOOL throwsOnStart;
@property BOOL throwsOnStop;
@property NSUInteger stops;
@end

@implementation TestRumbleEngine
- (BOOL)startAndReturnError:(NSError **)error {
    if (_throwsOnStart)
        [NSException raise:NSInternalInconsistencyException format:@"Controller disconnected"];
    return YES;
}
- (id)createPlayerWithPattern:(CHHapticPattern *)pattern error:(NSError **)error {
    return _player;
}
- (void)stopWithCompletionHandler:(void (^)(NSError *))handler {
    ++_stops;
    if (_throwsOnStop)
        [NSException raise:NSInternalInconsistencyException format:@"Controller disconnected"];
    if (handler != nil)
        handler(nil);
}
@end

@interface TestRumbleController : NSObject
@property(strong) TestRumbleEngine *engine;
@end

@implementation TestRumbleController
- (id)haptics { return self; }
- (NSString *)vendorName { return @"Test controller"; }
- (id)createEngineWithLocality:(GCHapticsLocality)locality { return _engine; }
@end

static TestRumbleController *MakeController(void) {
    TestRumbleController *controller = [TestRumbleController new];
    controller.engine = [TestRumbleEngine new];
    controller.engine.player = [TestRumblePlayer new];
    return controller;
}

static void DrainRumbleQueue(SunPadControllerRumble *rumble) {
    dispatch_queue_t queue = [rumble valueForKey:@"queue"];
    dispatch_sync(queue, ^{});
}

static void TestControllerDisconnect(void) {
    SunPadControllerRumble *rumble = [SunPadControllerRumble new];
    TestRumbleController *controller = MakeController();
    [rumble useController:(id)controller];
    DrainRumbleQueue(rumble);

    // Core Haptics can throw even when the caller supplies an NSError pointer.
    controller.engine.player.throwsOnStop = YES;
    controller.engine.throwsOnStop = YES;
    controller.engine.stoppedHandler(CHHapticEngineStoppedReasonGameControllerDisconnect);
    DrainRumbleQueue(rumble);
    [rumble useController:nil];
    DrainRumbleQueue(rumble);
    assert(controller.engine.player.stops == 1);
    assert(controller.engine.stops == 1);
    assert([rumble valueForKey:@"player"] == nil);
    assert([rumble valueForKey:@"engine"] == nil);

    TestRumbleController *replacement = MakeController();
    [rumble useController:(id)replacement];
    DrainRumbleQueue(rumble);
    rumble.allowed = YES;
    assert([rumble setRumbleEnabled:YES]);
    DrainRumbleQueue(rumble);
    assert(replacement.engine.player.starts == 1);
    [rumble useController:nil];
    DrainRumbleQueue(rumble);
}

static void TestDisableAfterEngineStops(void) {
    SunPadControllerRumble *rumble = [SunPadControllerRumble new];
    TestRumbleController *controller = MakeController();
    [rumble useController:(id)controller];
    DrainRumbleQueue(rumble);
    rumble.allowed = YES;
    controller.engine.player.throwsOnStop = YES;
    rumble.allowed = NO;
    DrainRumbleQueue(rumble);
    assert(controller.engine.player.stops == 1);
    [rumble useController:nil];
    DrainRumbleQueue(rumble);
}

static void TestPlaybackAfterEngineStops(void) {
    for (BOOL stop : {NO, YES}) {
        SunPadControllerRumble *rumble = [SunPadControllerRumble new];
        TestRumbleController *controller = MakeController();
        [rumble useController:(id)controller];
        DrainRumbleQueue(rumble);
        rumble.allowed = YES;
        if (stop) {
            assert([rumble setRumbleEnabled:YES]);
            DrainRumbleQueue(rumble);
            controller.engine.player.throwsOnStop = YES;
        } else {
            controller.engine.player.throwsOnStart = YES;
        }
        assert([rumble setRumbleEnabled:!stop]);
        DrainRumbleQueue(rumble);
        assert(controller.engine.player.starts == 1);
        assert(![rumble setRumbleEnabled:YES]);
        [rumble useController:nil];
        DrainRumbleQueue(rumble);
    }
}

static void TestDisconnectDuringSetup(void) {
    SunPadControllerRumble *rumble = [SunPadControllerRumble new];
    TestRumbleController *controller = MakeController();
    controller.engine.throwsOnStart = YES;
    [rumble useController:(id)controller];
    DrainRumbleQueue(rumble);
    rumble.allowed = YES;
    assert(![rumble setRumbleEnabled:YES]);
    assert(controller.engine.stops == 1);
    assert([rumble valueForKey:@"engine"] == nil);

    controller.engine.throwsOnStart = NO;
    [rumble useController:(id)controller];
    DrainRumbleQueue(rumble);
    assert([rumble setRumbleEnabled:YES]);
    DrainRumbleQueue(rumble);
    [rumble useController:nil];
    DrainRumbleQueue(rumble);
}

int main(void) {
    @autoreleasepool {
        SunPadControllerRumble *rumble = [SunPadControllerRumble sharedRumble];
        assert(rumble == [SunPadControllerRumble sharedRumble]);

        // Off by default: nothing rumbles until the setting allows it.
        assert(!rumble.allowed);
        assert(!SunPadSetRumble(true));
        assert(!SunPadSetRumble(false));

        // Allowed but no controller with haptics: still not handled.
        rumble.allowed = YES;
        assert(rumble.allowed);
        [rumble useController:nil];
        assert(!SunPadSetRumble(true));
        assert(![rumble setRumbleEnabled:YES]);

        rumble.allowed = NO;
        assert(!rumble.allowed);
        assert(!SunPadSetRumble(true));

        DrainRumbleQueue(rumble);
        TestControllerDisconnect();
        TestDisableAfterEngineStops();
        TestPlaybackAfterEngineStops();
        TestDisconnectDuringSetup();
        std::cout << "SunPad controller rumble regression test passed\n";
    }
    return 0;
}
