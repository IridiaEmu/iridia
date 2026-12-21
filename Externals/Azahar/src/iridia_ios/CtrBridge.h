// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

/// 3DS buttons, in the core's order.
typedef NS_ENUM(NSInteger, CtrButton) {
  CtrButtonA, CtrButtonB, CtrButtonX, CtrButtonY,
  CtrButtonUp, CtrButtonDown, CtrButtonLeft, CtrButtonRight,
  CtrButtonL, CtrButtonR, CtrButtonStart, CtrButtonSelect,
  CtrButtonDebug, CtrButtonGpio14, CtrButtonZL, CtrButtonZR,
  CtrButtonHome, CtrButtonPower,
};

@interface CtrTitle : NSObject
@property (nonatomic, copy) NSString *path;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) uint64_t programID;
/// 48x48 RGBA icon from the program's SMDH, or nil.
@property (nonatomic, nullable, copy) NSData *iconRGBA;
@end

@interface CtrPerf : NSObject
@property (nonatomic) float fps;
@property (nonatomic) float speed;
@property (nonatomic) uint64_t frames;
@end

@interface CtrBridge : NSObject

/// Sets the core's user folder (saves, system data, keys, states). Call once before anything else.
+ (void)startWithUserDir:(NSString *)userDir;
/// Where a user's own aes_keys.txt and seeddb.bin go.
+ (NSString *)systemDataDir;
+ (BOOL)hasKeys;
/// Reads the name, program ID and icon of a .3ds/.cci/.3dsx/.cxi file or an installed program's content.
+ (nullable CtrTitle *)titleForFile:(NSString *)path;
/// Installs a .cia into the emulated SD card (games, updates and extra content). Returns nil on success,
/// otherwise a message for the player.
+ (nullable NSString *)installCIA:(NSString *)path;
/// True when the program in this .cia is already installed.
/// 0 when the file isn't a readable CIA.
+ (uint64_t)programIDOfCIA:(NSString *)path;
+ (BOOL)isCIAInstalled:(NSString *)path;
/// Installed games (not updates or extra content), with `path` set to the content the core boots.
+ (NSArray<CtrTitle *> *)installedTitles;

/// Loads a program and starts the emulation thread. `top` and `bottom` are the two screens' layers
/// (sizes in pixels). Returns nil on success, otherwise a message for the player.
/// Launch and install failures return a code the app turns into words: CTR_ENCRYPTED, CTR_INVALID, CTR_GBA,
/// CTR_SYSTEM_FILES, CTR_UNREADABLE, CTR_INSTALL_FAILED, or "CTR_FAILED <n>".
+ (nullable NSString *)launch:(NSString *)path
                          top:(CAMetalLayer *)top topWidth:(int)tw topHeight:(int)th
                       bottom:(CAMetalLayer *)bottom bottomWidth:(int)bw bottomHeight:(int)bh;
+ (BOOL)isRunning;
+ (void)stop;
+ (void)setPaused:(BOOL)paused;
+ (void)setFastForward:(BOOL)on;
+ (void)resizeTopWidth:(int)width height:(int)height;
+ (void)resizeBottomWidth:(int)width height:(int)height;

+ (void)setButton:(CtrButton)button pressed:(BOOL)pressed;
/// -1...1 on each axis, up is +y.
+ (void)setCirclePadX:(float)x y:(float)y;
+ (void)setCStickX:(float)x y:(float)y;
/// Touch on the bottom screen, 0...1 on each axis from the top left.
+ (void)touchAtX:(float)x y:(float)y;
+ (void)touchEnded;

+ (void)saveStateSlot:(int)slot;
+ (void)loadStateSlot:(int)slot;
+ (nullable NSString *)stateFileForSlot:(int)slot;

+ (CtrPerf *)perf;

/// Both screens at the 3DS's own size (top above bottom) as PNG data, delivered on the main queue (nil on failure).
+ (void)screenshot:(void (^)(NSData *_Nullable png))done;

@end

NS_ASSUME_NONNULL_END
