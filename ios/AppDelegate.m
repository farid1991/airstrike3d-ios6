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

@implementation AppDelegate {
    BOOL _engineFailed;
}

- (NSString *)userDataPath {
    NSArray *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    return [[docs objectAtIndex:0] stringByAppendingPathComponent:@"AirStrike3D/data"];
}

- (BOOL)hasDataAtPath:(NSString *)path {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in [NSArray arrayWithObjects:@"ui.dat", @"missions.txt", @"mission1.awl", nil]) {
        if (![fm fileExistsAtPath:[path stringByAppendingPathComponent:name]]) return NO;
    }
    return YES;
}

- (void)showMessage:(NSString *)message {
    UILabel *label = [[[UILabel alloc] initWithFrame:[[UIScreen mainScreen] bounds]] autorelease];
    label.backgroundColor = [UIColor blackColor];
    label.textColor = [UIColor whiteColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:16.0f];
    label.numberOfLines = 0;
    label.text = message;

    AirStrikeViewController *vc = [[[AirStrikeViewController alloc] init] autorelease];
    vc.view = label;
    self.window.rootViewController = vc;
}

- (void)startGameOrShowMessage {
    if (self.gameView || _engineFailed) return;

    // Bundled assets first, then Documents/AirStrike3D/data
    NSString *dataPath = [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent:@"data"];
    if (![self hasDataAtPath:dataPath]) {
        dataPath = [self userDataPath];
    }
    if (![self hasDataAtPath:dataPath]) {
        // Create the folder so files can be copied straight into it
        [[NSFileManager defaultManager] createDirectoryAtPath:dataPath
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
        [self showMessage:[NSString stringWithFormat:
            @"Data not found\n\nPlace the game data files in:\n%@\n\nThen reopen the game.", dataPath]];
        return;
    }

    CGRect bounds = [[UIScreen mainScreen] bounds];
    AirStrikeViewController *vc = [[[AirStrikeViewController alloc] init] autorelease];
    self.gameView = [[[AirStrikeView alloc] initWithFrame:bounds] autorelease];
    self.gameView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    vc.view = self.gameView;
    self.window.rootViewController = vc;

    if (![self.gameView startEngineWithDataPath:dataPath]) {
        _engineFailed = YES;
        self.gameView = nil;
        [self showMessage:[NSString stringWithFormat:
            @"Could not load game data\n\nCheck the files in:\n%@", dataPath]];
    }
}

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

    [self startGameOrShowMessage];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationWillResignActive:(UIApplication *)application {
    [self.gameView pauseLoop];
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    // Data may have been copied while the app was in the background
    [self startGameOrShowMessage];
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
