#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// OldGram: no liquid glass: a control the app draws in the classic switch look (a 51×31 track and a round white knob
// with a soft shadow, the icons on the knob) instead of a UISwitch, which UIKit draws as Liquid Glass on iOS 26 and
// later. It keeps the UISwitch API its callers use.
@interface TGIconSwitchView : UIControl

@property (nonatomic, getter=isOn) BOOL on;
@property (nonatomic, strong) UIColor *onTintColor;
@property (nonatomic, strong) UIColor *thumbTintColor;

- (void)setOn:(BOOL)on animated:(BOOL)animated;

- (void)setPositiveContentColor:(UIColor *)color;
- (void)setNegativeContentColor:(UIColor *)color;
- (void)updateIsLocked:(bool)isLocked;

@end
