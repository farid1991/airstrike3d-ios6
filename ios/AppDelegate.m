/* SPDX-License-Identifier: GPL-3.0-or-later */

#import "AppDelegate.h"
#import "AirStrikeView.h"
#import <AVFoundation/AVFoundation.h>

extern void hb_set_savedir(const char *path);

@interface AirStrikeViewController : UIViewController
@end

@implementation AirStrikeViewController
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    return UIInterfaceOrientationIsLandscape(orientation);
}
- (NSUInteger)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskLandscape;
}
- (BOOL)shouldAutorotate {
    return YES;
}
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [[UIApplication sharedApplication] setStatusBarHidden:YES withAnimation:UIStatusBarAnimationNone];

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryAmbient error:nil];
    [session setActive:YES error:nil];

    NSArray *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    if ([docs count] > 0) {
        hb_set_savedir([[docs objectAtIndex:0] UTF8String]);
    }

    CGRect bounds = [[UIScreen mainScreen] bounds];
    self.window = [[[UIWindow alloc] initWithFrame:bounds] autorelease];

    AirStrikeViewController *vc = [[[AirStrikeViewController alloc] init] autorelease];
    self.gameView = [[[AirStrikeView alloc] initWithFrame:bounds] autorelease];
    self.gameView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    vc.view = self.gameView;

    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];

    NSString *dataPath = [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent:@"data"];
    [self.gameView startEngineWithDataPath:dataPath];
    return YES;
}

- (void)applicationWillResignActive:(UIApplication *)application {
    [self.gameView pauseLoop];
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    [self.gameView resumeLoop];
}

- (void)applicationWillTerminate:(UIApplication *)application {
    [self.gameView shutdownEngine];
}

- (void)dealloc {
    [_gameView release];
    [_window release];
    [super dealloc];
}

@end
