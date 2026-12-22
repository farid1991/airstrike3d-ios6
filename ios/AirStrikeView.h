/* SPDX-License-Identifier: GPL-3.0-or-later
 * Air Strike 3D — 32-bit iOS 6 OpenGL ES View Header
 * Generated for Air Strike 3D (com.divogames.airstrike3d)
 */

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>

@interface AirStrikeView : UIView

- (BOOL)startEngineWithDataPath:(NSString *)dataPath;
- (void)pauseLoop;
- (void)resumeLoop;
- (void)shutdownEngine;

@end
