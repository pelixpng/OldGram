#import <LegacyComponents/TGIconSwitchView.h>

#import <LegacyComponents/LegacyComponents.h>

#import "LegacyComponentsInternal.h"

#import "TGAnimationUtils.h"

// OldGram: no liquid glass: the switch is drawn here in the classic iOS 13–18 look, with layers for the track, the knob
// and the knob's shadow: the track is filled with the tint color when off (red while it shows icons) and `onTintColor`
// when on, and the knob widens while a finger is on it. A tap flips it; a drag moves the knob to the side under the
// finger, which it takes when the finger lifts. The icons sit at the knob's center. It used to be a UISwitch, which
// UIKit draws as Liquid Glass on iOS 26 and later.
static const CGFloat TGIconSwitchKnobInset = 2.0;
static const CGFloat TGIconSwitchPressedKnobExtension = 7.0;
static const CGFloat TGIconSwitchDragThreshold = 4.0;
static const NSTimeInterval TGIconSwitchAnimationDuration = 0.25;

@interface TGIconSwitchView () {
    CALayer *_contentLayer;
    CALayer *_trackLayer;
    CALayer *_knobShadowLayer;
    CALayer *_knobLayer;
    CALayer *_knobContentLayer;
    CALayer *_offIconLayer;
    CALayer *_onIconLayer;
    UIColor *_positiveContentColor;
    UIColor *_negativeContentColor;
    UIColor *_explicitTintColor;
    
    BOOL _on;
    bool _isKnobOn;
    bool _isPressed;
    bool _trackingDidMove;
    CGPoint _trackingStartLocation;
    
    bool _stateIsOn;
    NSNumber *_isLocked;
}

@end

@implementation TGIconSwitchView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.isAccessibilityElement = true;
        if (@available(iOS 17.0, *)) {
            self.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitToggleButton;
        } else {
            // UISwitch's own trait, which iOS 17 made public as UIAccessibilityTraitToggleButton.
            self.accessibilityTraits = UIAccessibilityTraitButton | (UIAccessibilityTraits)0x20000000000000ULL;
        }
        
        _contentLayer = [[CALayer alloc] init];
        _trackLayer = [[CALayer alloc] init];
        
        _knobShadowLayer = [[CALayer alloc] init];
        _knobShadowLayer.shadowColor = [UIColor blackColor].CGColor;
        _knobShadowLayer.shadowOpacity = 0.15f;
        _knobShadowLayer.shadowRadius = 4.0;
        _knobShadowLayer.shadowOffset = CGSizeMake(0.0, 3.0);
        
        _knobLayer = [[CALayer alloc] init];
        _knobLayer.shadowColor = [UIColor blackColor].CGColor;
        _knobLayer.shadowOpacity = 0.06f;
        _knobLayer.shadowRadius = 0.5;
        _knobLayer.shadowOffset = CGSizeMake(0.0, 3.0);
        _knobLayer.borderWidth = TGScreenPixel;
        _knobLayer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.04f].CGColor;
        
        _knobContentLayer = [[CALayer alloc] init];
        _offIconLayer = [[CALayer alloc] init];
        _onIconLayer = [[CALayer alloc] init];
        _onIconLayer.opacity = 0.0f;
        
        [_contentLayer addSublayer:_trackLayer];
        [_contentLayer addSublayer:_knobShadowLayer];
        [_contentLayer addSublayer:_knobLayer];
        [_knobLayer addSublayer:_knobContentLayer];
        [_knobContentLayer addSublayer:_onIconLayer];
        [_knobContentLayer addSublayer:_offIconLayer];
        [self.layer addSublayer:_contentLayer];
        
        [self setImage:TGComponentsImageNamed(@"PermissionSwitchOff.png") forIconLayer:_offIconLayer];
        [self setImage:TGComponentsImageNamed(@"PermissionSwitchOn.png") forIconLayer:_onIconLayer];
        
        [self updateLayersAnimated:false];
    }
    return self;
}

- (CGSize)sizeThatFits:(CGSize)__unused size {
    return CGSizeMake(51.0, 31.0);
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(51.0, 31.0);
}

- (BOOL)isOn {
    return _on;
}

- (void)setOn:(BOOL)on {
    [self setOn:on animated:false];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    [self setKnobOn:on animated:animated];
    
    [self updateState:on animated:animated force:true];
}

- (void)setTintColor:(UIColor *)tintColor {
    _explicitTintColor = tintColor;
    [super setTintColor:tintColor];
    [self updateLayersAnimated:false];
}

- (void)setOnTintColor:(UIColor *)onTintColor {
    _onTintColor = onTintColor;
    [self updateLayersAnimated:false];
}

- (void)setThumbTintColor:(UIColor *)thumbTintColor {
    _thumbTintColor = thumbTintColor;
    [self updateLayersAnimated:false];
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    [self updateLayersAnimated:false];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    [self updateLayersAnimated:false];
}

- (bool)isPlain {
    return [_positiveContentColor isEqual:[UIColor clearColor]];
}

- (UIColor *)currentTrackColor {
    if (_isKnobOn) {
        if (_onTintColor != nil) {
            return _onTintColor;
        }
        return [UIColor colorWithRed:0x34 / 255.0 green:0xc7 / 255.0 blue:0x59 / 255.0 alpha:1.0];
    }
    if (![self isPlain]) {
        return [UIColor redColor];
    }
    if (_explicitTintColor != nil) {
        return _explicitTintColor;
    }
    if (@available(iOS 12.0, *)) {
        if (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0x39 / 255.0 green:0x39 / 255.0 blue:0x3d / 255.0 alpha:1.0];
        }
    }
    return [UIColor colorWithRed:0xe9 / 255.0 green:0xe9 / 255.0 blue:0xea / 255.0 alpha:1.0];
}

- (CGRect)knobFrameForBounds:(CGRect)bounds {
    CGFloat height = MAX(0.0, bounds.size.height - TGIconSwitchKnobInset * 2.0);
    CGFloat width = height;
    if (_isPressed) {
        width = MAX(height, MIN(bounds.size.width - TGIconSwitchKnobInset * 2.0, height + TGIconSwitchPressedKnobExtension));
    }
    CGFloat x = _isKnobOn ? (bounds.size.width - TGIconSwitchKnobInset - width) : TGIconSwitchKnobInset;
    return CGRectMake(x, TGIconSwitchKnobInset, width, height);
}

- (void)updateLayersAnimated:(bool)animated {
    CGRect bounds = CGRectMake(0.0, 0.0, self.bounds.size.width, self.bounds.size.height);
    CGRect knobFrame = [self knobFrameForBounds:bounds];
    CGFloat knobRadius = knobFrame.size.height * 0.5;
    UIBezierPath *knobPath = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0, 0.0, knobFrame.size.width, knobFrame.size.height) cornerRadius:knobRadius];
    UIColor *thumbColor = _thumbTintColor != nil ? _thumbTintColor : [UIColor whiteColor];
    
    [CATransaction begin];
    if (animated) {
        [CATransaction setAnimationDuration:TGIconSwitchAnimationDuration];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
    } else {
        [CATransaction setDisableActions:true];
    }
    
    _contentLayer.frame = bounds;
    _contentLayer.opacity = self.enabled ? 1.0f : 0.5f;
    
    _trackLayer.frame = bounds;
    _trackLayer.cornerRadius = bounds.size.height * 0.5;
    _trackLayer.backgroundColor = [self currentTrackColor].CGColor;
    
    for (CALayer *layer in @[_knobShadowLayer, _knobLayer]) {
        layer.frame = knobFrame;
        layer.cornerRadius = knobRadius;
        layer.shadowPath = knobPath.CGPath;
    }
    _knobLayer.backgroundColor = thumbColor.CGColor;
    
    // Its origin is the knob's center, where the icons sit.
    _knobContentLayer.bounds = CGRectMake(-knobFrame.size.width * 0.5, -knobFrame.size.height * 0.5, knobFrame.size.width, knobFrame.size.height);
    _knobContentLayer.position = CGPointMake(knobFrame.size.width * 0.5, knobFrame.size.height * 0.5);
    
    [CATransaction commit];
}

- (void)setKnobOn:(bool)isKnobOn animated:(bool)animated {
    _isKnobOn = isKnobOn;
    [self updateLayersAnimated:animated];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event {
    _trackingStartLocation = [touch locationInView:self];
    _trackingDidMove = false;
    _isPressed = true;
    [self updateLayersAnimated:true];
    return true;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)__unused event {
    CGPoint location = [touch locationInView:self];
    if (!_trackingDidMove) {
        if (ABS(location.x - _trackingStartLocation.x) < TGIconSwitchDragThreshold) {
            return true;
        }
        _trackingDidMove = true;
    }
    bool isKnobOn = location.x > self.bounds.size.width * 0.5;
    if (isKnobOn != _isKnobOn) {
        [self setKnobOn:isKnobOn animated:true];
        [self updateState:isKnobOn animated:true force:false];
    }
    return true;
}

- (void)endTrackingWithTouch:(UITouch *)__unused touch withEvent:(UIEvent *)__unused event {
    bool value = _trackingDidMove ? _isKnobOn : !_on;
    [self finishTrackingWithValue:value];
}

- (void)cancelTrackingWithEvent:(UIEvent *)__unused event {
    [self finishTrackingWithValue:_on];
}

- (void)finishTrackingWithValue:(bool)value {
    bool valueChanged = value != (bool)_on;
    _isPressed = false;
    _trackingDidMove = false;
    _on = value;
    [self setKnobOn:value animated:true];
    [self updateState:value animated:true force:false];
    if (valueChanged) {
        UIImpactFeedbackGenerator *feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [feedbackGenerator impactOccurred];
        [self sendActionsForControlEvents:UIControlEventValueChanged];
    }
}

- (NSString *)accessibilityValue {
    return _on ? @"1" : @"0";
}

- (BOOL)accessibilityActivate {
    if (!self.enabled) {
        return false;
    }
    [self setOn:!_on animated:true];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return true;
}

- (void)setImage:(UIImage *)image forIconLayer:(CALayer *)layer {
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    layer.contents = (__bridge id)image.CGImage;
    if (image != nil) {
        layer.contentsScale = image.scale;
    }
    layer.bounds = CGRectMake(0.0, 0.0, image.size.width, image.size.height);
    layer.position = CGPointZero;
    [CATransaction commit];
}

- (void)setIconLayer:(CALayer *)layer opacity:(float)opacity {
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    layer.opacity = opacity;
    [CATransaction commit];
}

- (void)updateState:(bool)on animated:(bool)animated force:(bool)force {
    if (_stateIsOn != on || force) {
        _stateIsOn = on;
        
        if ([self isPlain]) {
            [self setIconLayer:_offIconLayer opacity:(_isLocked.boolValue && !on) ? 1.0f : 0.0f];
            return;
        }
    
        if (on) {
            [self setIconLayer:_onIconLayer opacity:1.0f];
            [self setIconLayer:_offIconLayer opacity:0.0f];
        } else {
            [self setIconLayer:_onIconLayer opacity:0.0f];
            [self setIconLayer:_offIconLayer opacity:1.0f];
        }
        
        if (animated) {
            if (on) {
                [_offIconLayer animateAlphaFrom:1.0f to:0.0f duration:0.25 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
                [_offIconLayer animateScaleFrom:1.0f to:0.2f duration:0.251 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
                [_onIconLayer animateAlphaFrom:0.0f to:1.0f duration:0.25 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
                [_onIconLayer animateSpringScaleFrom:0.2f to:1.0f duration:0.5 removeOnCompletion:true completion:nil];
            } else {
                [_onIconLayer animateAlphaFrom:1.0f to:0.0f duration:0.25 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
                [_onIconLayer animateScaleFrom:1.0f to:0.2f duration:0.251 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
                [_offIconLayer animateAlphaFrom:0.0f to:1.0f duration:0.25 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
                [_offIconLayer animateSpringScaleFrom:0.2f to:1.0f duration:0.5 removeOnCompletion:true completion:nil];
            }
        }
    }
}

- (void)setPositiveContentColor:(UIColor *)color {
    _positiveContentColor = color;
    [self setImage:TGTintedImage(TGComponentsImageNamed(@"PermissionSwitchOn.png"), color) forIconLayer:_onIconLayer];
    
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _onIconLayer.hidden = [self isPlain];
    [CATransaction commit];
    [self updateState:_on animated:false force:true];
    if (_negativeContentColor) {
        [self setNegativeContentColor:_negativeContentColor];
    }
    [self updateLayersAnimated:false];
}

- (void)setNegativeContentColor:(UIColor *)color {
    _negativeContentColor = color;
    if (_isLocked.boolValue || [self isPlain]) {
        [self setImage:TGTintedImage(TGComponentsImageNamed(@"Item List/SwitchLockIcon"), color) forIconLayer:_offIconLayer];
    } else {
        [self setImage:TGTintedImage(TGComponentsImageNamed(@"PermissionSwitchOff.png"), color) forIconLayer:_offIconLayer];
    }
}

- (void)updateIsLocked:(bool)isLocked {
    if (_isLocked == nil || _isLocked.boolValue != isLocked) {
        _isLocked = @(isLocked);
        
        if ([self isPlain]) {
            float previousOpacity = _offIconLayer.opacity;
            [self updateState:_on animated:false force:true];
            [_offIconLayer animateAlphaFrom:previousOpacity to:_offIconLayer.opacity duration:0.2 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
        }
        
        if (_negativeContentColor) {
            [self setNegativeContentColor:_negativeContentColor];
        }
    }
}

@end
