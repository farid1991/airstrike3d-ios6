/* SPDX-License-Identifier: GPL-3.0-or-later
 * Air Strike 3D — 32-bit iOS 6 OpenGL ES Wrapper & Multi-Touch Frontend
 * Interfaces with the portable C engine (SCR_W=568, SCR_H=320, RGB565)
 */

#import "AirStrikeView.h"
#import "as_ios_audio.h"

#include <math.h>
#include <stdlib.h>
#include "aw.h"

extern double hb_now(void);

#define TEX_W 1024
#define TEX_H 512
#define AS_STRETCH_FILL 0
#define AS_TEX_FILTER GL_NEAREST
#define AS_FRAME_INTERVAL 1
#define AS_TOUCH_OPACITY 0.72f

static u16 s_fb[SCR_W * SCR_H];

typedef struct {
    UITouch *touch;
    int active;
    CGPoint origin;
    CGPoint current;
} TouchPadState;

@interface AirStrikeView () {
    EAGLContext *_ctx;
    CAEAGLLayer *_eaglLayer;
    GLuint _framebuffer;
    GLuint _colorRenderbuffer;
    GLuint _texId;
    GLint _backingWidth;
    GLint _backingHeight;
    GLuint _program;
    GLint _attrPos;
    GLint _attrTex;
    GLint _uniTex;
    CADisplayLink *_displayLink;
    double _lastTime;
    BOOL _engineReady;
    BOOL _paused;

    TouchPadState _stick;
    UITouch *_btnTouches[4]; /* 0: Fire, 1: Missile, 2: Autofire, 3: Back */
    CGRect _btnRects[4];

    UIView *_stickBase;
    UIView *_stickKnob;
    UILabel *_btnViews[4];
    CGRect _stickRestFrame;
}
@end

@implementation AirStrikeView

+ (Class)layerClass {
    return [CAEAGLLayer class];
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.multipleTouchEnabled = YES;
        self.exclusiveTouch = NO;
        if ([self respondsToSelector:@selector(setContentScaleFactor:)]) {
            self.contentScaleFactor = [[UIScreen mainScreen] scale];
        }

        _eaglLayer = (CAEAGLLayer *)self.layer;
        _eaglLayer.opaque = YES;
        _eaglLayer.drawableProperties = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithBool:NO], kEAGLDrawablePropertyRetainedBacking,
            kEAGLColorFormatRGB565, kEAGLDrawablePropertyColorFormat,
            nil];

        _ctx = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
        if (!_ctx || ![EAGLContext setCurrentContext:_ctx]) {
            [self release];
            return nil;
        }

        [self setupGL];
        [self setupTouchOverlay];
        [self updateButtonLayout];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateButtonLayout];
    [EAGLContext setCurrentContext:_ctx];
    [self resizeRenderbuffer];
}

- (UILabel *)makeButtonLabel:(NSString *)text fontSize:(CGFloat)fs bg:(UIColor *)bg border:(UIColor *)border radius:(CGFloat)r {
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
    lbl.userInteractionEnabled = NO;
    lbl.text = text;
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [UIFont boldSystemFontOfSize:fs];
    lbl.backgroundColor = bg;
    lbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.8f];
    lbl.shadowOffset = CGSizeMake(0.0f, 1.0f);
    lbl.alpha = AS_TOUCH_OPACITY;
    lbl.layer.cornerRadius = r;
    lbl.layer.borderWidth = 2.0f;
    lbl.layer.borderColor = border.CGColor;
    lbl.layer.masksToBounds = YES;
    return lbl;
}

- (void)setupTouchOverlay {
    CGFloat baseSz = 104.0f;
    CGFloat knobSz = 42.0f;

    _stickBase = [[UIView alloc] initWithFrame:CGRectMake(0, 0, baseSz, baseSz)];
    _stickBase.userInteractionEnabled = NO;
    _stickBase.backgroundColor = [UIColor colorWithWhite:0.05f alpha:0.42f];
    _stickBase.alpha = AS_TOUCH_OPACITY;
    _stickBase.layer.cornerRadius = baseSz * 0.5f;
    _stickBase.layer.borderWidth = 2.0f;
    _stickBase.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.55f].CGColor;

    /* Directional arrows inside the pad ring */
    NSString *const arrows[4] = { @"\u25B2", @"\u25BC", @"\u25C0", @"\u25B6" };
    CGPoint arrowCenters[4] = {
        CGPointMake(baseSz * 0.5f, 14.0f),
        CGPointMake(baseSz * 0.5f, baseSz - 14.0f),
        CGPointMake(14.0f, baseSz * 0.5f),
        CGPointMake(baseSz - 14.0f, baseSz * 0.5f)
    };
    for (int i = 0; i < 4; i++) {
        UILabel *a = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 18.0f, 18.0f)];
        a.userInteractionEnabled = NO;
        a.center = arrowCenters[i];
        a.backgroundColor = [UIColor clearColor];
        a.text = arrows[i];
        a.textAlignment = NSTextAlignmentCenter;
        a.textColor = [UIColor colorWithWhite:1.0f alpha:0.8f];
        a.font = [UIFont boldSystemFontOfSize:11.0f];
        [_stickBase addSubview:a];
        [a release];
    }

    _stickKnob = [[UIView alloc] initWithFrame:CGRectMake((baseSz - knobSz) * 0.5f, (baseSz - knobSz) * 0.5f, knobSz, knobSz)];
    _stickKnob.userInteractionEnabled = NO;
    _stickKnob.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.42f];
    _stickKnob.layer.cornerRadius = knobSz * 0.5f;
    _stickKnob.layer.borderWidth = 2.0f;
    _stickKnob.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.9f].CGColor;
    [_stickBase addSubview:_stickKnob];
    [self addSubview:_stickBase];

    _btnViews[0] = [self makeButtonLabel:@"FIRE"
                                fontSize:13.0f
                                      bg:[UIColor colorWithRed:0.05f green:0.45f blue:0.85f alpha:0.55f]
                                  border:[UIColor colorWithRed:0.55f green:0.82f blue:1.0f alpha:0.9f]
                                  radius:29.0f];
    _btnViews[1] = [self makeButtonLabel:@"MSL"
                                fontSize:13.0f
                                      bg:[UIColor colorWithRed:0.85f green:0.50f blue:0.05f alpha:0.55f]
                                  border:[UIColor colorWithRed:1.0f green:0.82f blue:0.42f alpha:0.9f]
                                  radius:29.0f];
    _btnViews[2] = [self makeButtonLabel:@"AUTO"
                                fontSize:11.0f
                                      bg:[UIColor colorWithWhite:0.08f alpha:0.55f]
                                  border:[UIColor colorWithWhite:1.0f alpha:0.65f]
                                  radius:8.0f];
    _btnViews[3] = [self makeButtonLabel:@"BACK"
                                fontSize:11.0f
                                      bg:[UIColor colorWithWhite:0.08f alpha:0.55f]
                                  border:[UIColor colorWithWhite:1.0f alpha:0.65f]
                                  radius:8.0f];

    for (int i = 0; i < 4; i++) {
        [self addSubview:_btnViews[i]];
    }
}

- (void)updateButtonLayout {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat pad = 16.0f;
    CGFloat sz = 58.0f;
    CGFloat stickSz = 104.0f;

    _btnRects[0] = CGRectMake(w - pad - sz, h - pad - sz, sz, sz);                 /* FIRE */
    _btnRects[1] = CGRectMake(w - pad * 2.0f - sz * 2.0f, h - pad - sz, sz, sz);   /* MISSILE */
    _btnRects[2] = CGRectMake(w - pad - 54.0f, pad + 6.0f, 54.0f, 34.0f);          /* AUTOFIRE */
    _btnRects[3] = CGRectMake(pad, pad + 6.0f, 58.0f, 34.0f);                      /* BACK / PAUSE */

    for (int i = 0; i < 4; i++) {
        _btnViews[i].transform = CGAffineTransformIdentity;
        _btnViews[i].frame = _btnRects[i];
    }

    _stickRestFrame = CGRectMake(pad + 2.0f, h - pad - stickSz + 2.0f, stickSz, stickSz);
    [self updateTouchOverlay];
}

- (void)updateTouchOverlay {
    CGFloat baseHalf = 52.0f;
    CGFloat maxR = 32.0f;

    if (_stick.active) {
        _stickBase.center = _stick.origin;
        _stickBase.alpha = 1.0f;
        CGFloat dx = _stick.current.x - _stick.origin.x;
        CGFloat dy = _stick.current.y - _stick.origin.y;
        CGFloat dist = sqrtf(dx * dx + dy * dy);
        if (dist > maxR && dist > 0.0f) {
            dx = dx * maxR / dist;
            dy = dy * maxR / dist;
        }
        _stickKnob.center = CGPointMake(baseHalf + dx, baseHalf + dy);
    } else {
        _stickBase.frame = _stickRestFrame;
        _stickBase.alpha = AS_TOUCH_OPACITY;
        _stickKnob.center = CGPointMake(baseHalf, baseHalf);
    }

    for (int i = 0; i < 4; i++) {
        _btnViews[i].alpha = _btnTouches[i] ? 1.0f : AS_TOUCH_OPACITY;
        _btnViews[i].transform = _btnTouches[i] ? CGAffineTransformMakeScale(0.94f, 0.94f) : CGAffineTransformIdentity;
    }
}

- (GLuint)compileShader:(GLenum)type source:(const char *)src {
    GLuint s = glCreateShader(type);
    GLint ok = 0;
    glShaderSource(s, 1, &src, NULL);
    glCompileShader(s);
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[256];
        glGetShaderInfoLog(s, sizeof(log), NULL, log);
        NSLog(@"AirStrike GLSL error: %s", log);
    }
    return s;
}

- (void)setupShaders {
    static const char *vsh =
        "attribute vec2 aPos;\n"
        "attribute vec2 aTex;\n"
        "varying vec2 vTex;\n"
        "void main() {\n"
        "  vTex = aTex;\n"
        "  gl_Position = vec4(aPos, 0.0, 1.0);\n"
        "}\n";
    static const char *fsh =
        "precision mediump float;\n"
        "varying vec2 vTex;\n"
        "uniform sampler2D uTex;\n"
        "void main() {\n"
        "  gl_FragColor = texture2D(uTex, vTex);\n"
        "}\n";

    GLuint vs = [self compileShader:GL_VERTEX_SHADER source:vsh];
    GLuint fs = [self compileShader:GL_FRAGMENT_SHADER source:fsh];
    _program = glCreateProgram();
    glAttachShader(_program, vs);
    glAttachShader(_program, fs);
    glLinkProgram(_program);
    glDeleteShader(vs);
    glDeleteShader(fs);

    _attrPos = glGetAttribLocation(_program, "aPos");
    _attrTex = glGetAttribLocation(_program, "aTex");
    _uniTex = glGetUniformLocation(_program, "uTex");
}

- (void)setupGL {
    [EAGLContext setCurrentContext:_ctx];

    glGenFramebuffers(1, &_framebuffer);
    glGenRenderbuffers(1, &_colorRenderbuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, _framebuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, _colorRenderbuffer);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, _colorRenderbuffer);
    [self setupShaders];

    glGenTextures(1, &_texId);
    glBindTexture(GL_TEXTURE_2D, _texId);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, AS_TEX_FILTER);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, AS_TEX_FILTER);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 2);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGB, TEX_W, TEX_H, 0, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, NULL);

    [self resizeRenderbuffer];
}

- (void)resizeRenderbuffer {
    glBindRenderbuffer(GL_RENDERBUFFER, _colorRenderbuffer);
    [_ctx renderbufferStorage:GL_RENDERBUFFER fromDrawable:_eaglLayer];
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &_backingWidth);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &_backingHeight);
}

- (BOOL)startEngineWithDataPath:(NSString *)dataPath {
    if (_engineReady) return YES;
    if (game_init([dataPath UTF8String]) != 0) {
        NSLog(@"AirStrike3D: game_init failed for path %@", dataPath);
        return NO;
    }
    as_ios_audio_init();
    _engineReady = YES;
    _lastTime = hb_now();
    [self resumeLoop];
    return YES;
}

- (void)pauseLoop {
    if (_paused) return;
    _paused = YES;
    if (_engineReady) game_pause();
    as_ios_audio_set_active(0);
    [_displayLink invalidate];
    _displayLink = nil;
}

- (void)resumeLoop {
    if (!_engineReady) return;
    _paused = NO;
    _lastTime = hb_now();
    as_ios_audio_set_active(1);
    if (!_displayLink) {
        _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tickFrame:)];
        _displayLink.frameInterval = AS_FRAME_INTERVAL;
        [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSDefaultRunLoopMode];
    }
}

- (void)shutdownEngine {
    if (!_engineReady && !_ctx) return;
    [self pauseLoop];
    _engineReady = NO;
    as_ios_audio_shutdown();
    [EAGLContext setCurrentContext:_ctx];
    if (_texId) { glDeleteTextures(1, &_texId); _texId = 0; }
    if (_program) { glDeleteProgram(_program); _program = 0; }
    if (_framebuffer) { glDeleteFramebuffers(1, &_framebuffer); _framebuffer = 0; }
    if (_colorRenderbuffer) { glDeleteRenderbuffers(1, &_colorRenderbuffer); _colorRenderbuffer = 0; }
    [EAGLContext setCurrentContext:nil];
    [_ctx release];
    _ctx = nil;
}

- (int)collectInputKeys {
    int keys = 0;
    if (_stick.active) {
        CGFloat dx = _stick.current.x - _stick.origin.x;
        CGFloat dy = _stick.current.y - _stick.origin.y;
        const CGFloat deadzone = 10.0f;
        if (dx < -deadzone) keys |= KEY_LEFT;
        if (dx >  deadzone) keys |= KEY_RIGHT;
        if (dy < -deadzone) keys |= KEY_UP;
        if (dy >  deadzone) keys |= KEY_DOWN;
    }
    if (_btnTouches[0]) keys |= KEY_FIRE;
    if (_btnTouches[1]) keys |= KEY_MISSILE;
    if (_btnTouches[2]) keys |= KEY_AUTOFIRE;
    if (_btnTouches[3]) keys |= KEY_BACK;
    return keys;
}

- (void)tickFrame:(CADisplayLink *)sender {
    double now = hb_now();
    float dt = (float)(now - _lastTime);
    _lastTime = now;
    if (dt < 0.0f) dt = 0.0f;
    if (dt > 0.05f) dt = 0.05f;

    game_step([self collectInputKeys], dt);
    if (g_want_exit) {
        g_want_exit = 0;
        [self shutdownEngine];
        exit(0);
        return;
    }
    game_render(s_fb, SCR_W);
    [self presentFramebuffer];
}

- (void)presentFramebuffer {
    if (!_ctx || _backingWidth <= 0 || _backingHeight <= 0) return;
    [EAGLContext setCurrentContext:_ctx];

    glBindFramebuffer(GL_FRAMEBUFFER, _framebuffer);
    glViewport(0, 0, _backingWidth, _backingHeight);
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);

    glBindTexture(GL_TEXTURE_2D, _texId);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, SCR_W, SCR_H, GL_RGB, GL_UNSIGNED_SHORT_5_6_5, s_fb);

    float sx = 1.0f, sy = 1.0f;
    if (!AS_STRETCH_FILL) {
        float viewAspect = (float)_backingWidth / (float)_backingHeight;
        float gameAspect = (float)SCR_W / (float)SCR_H;
        if (viewAspect > gameAspect) {
            sx = gameAspect / viewAspect;
        } else {
            sy = viewAspect / gameAspect;
        }
    }

    const GLfloat uMax = (GLfloat)SCR_W / (GLfloat)TEX_W;
    const GLfloat vMax = (GLfloat)SCR_H / (GLfloat)TEX_H;
    const GLfloat verts[8] = {
        -sx, -sy,
         sx, -sy,
        -sx,  sy,
         sx,  sy
    };
    const GLfloat uvs[8] = {
        0.0f, vMax,
        uMax, vMax,
        0.0f, 0.0f,
        uMax, 0.0f
    };

    glUseProgram(_program);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, _texId);
    glUniform1i(_uniTex, 0);
    glEnableVertexAttribArray(_attrPos);
    glEnableVertexAttribArray(_attrTex);
    glVertexAttribPointer(_attrPos, 2, GL_FLOAT, GL_FALSE, 0, verts);
    glVertexAttribPointer(_attrTex, 2, GL_FLOAT, GL_FALSE, 0, uvs);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    glDisableVertexAttribArray(_attrPos);
    glDisableVertexAttribArray(_attrTex);

    glBindRenderbuffer(GL_RENDERBUFFER, _colorRenderbuffer);
    [_ctx presentRenderbuffer:GL_RENDERBUFFER];
}

#pragma mark - Multi-Touch Controls

- (int)buttonIndexForPoint:(CGPoint)pt {
    for (int i = 0; i < 4; i++) {
        if (CGRectContainsPoint(CGRectInset(_btnRects[i], -10.0f, -10.0f), pt)) {
            return i;
        }
    }
    return -1;
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    CGFloat halfW = self.bounds.size.width * 0.5f;
    for (UITouch *t in touches) {
        CGPoint pt = [t locationInView:self];
        int btn = [self buttonIndexForPoint:pt];
        if (btn >= 0) {
            _btnTouches[btn] = t;
            continue;
        }
        if (pt.x < halfW && !_stick.active) {
            _stick.active = 1;
            _stick.touch = t;
            _stick.origin = pt;
            _stick.current = pt;
        }
    }
    [self updateTouchOverlay];
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) {
        if (_stick.active && _stick.touch == t) {
            _stick.current = [t locationInView:self];
        }
    }
    [self updateTouchOverlay];
}

- (void)clearTouches:(NSSet *)touches {
    for (UITouch *t in touches) {
        if (_stick.active && _stick.touch == t) {
            _stick.active = 0;
            _stick.touch = nil;
        }
        for (int i = 0; i < 4; i++) {
            if (_btnTouches[i] == t) _btnTouches[i] = nil;
        }
    }
    [self updateTouchOverlay];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [self clearTouches:touches];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self clearTouches:touches];
}

- (void)dealloc {
    [self shutdownEngine];
    [_stickKnob release];
    [_stickBase release];
    for (int i = 0; i < 4; i++) {
        [_btnViews[i] release];
    }
    [super dealloc];
}

@end
