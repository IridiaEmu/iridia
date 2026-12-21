// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

#import "CtrBridge.h"
#import <UIKit/UIKit.h>

#include <atomic>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <thread>
#include <fmt/format.h>
#include <pthread.h>
#include "audio_core/sink_details.h"
#include "common/file_util.h"
#include "common/logging/backend.h"
#include "common/logging/filter.h"
#include "common/param_package.h"
#include "common/settings.h"
#include "core/3ds.h"
#include "core/core.h"
#include "core/frontend/applets/mii_selector.h"
#include "core/frontend/applets/swkbd.h"
#include "core/frontend/emu_window.h"
#include "core/frontend/framebuffer_layout.h"
#include "core/frontend/input.h"
#include "core/hle/service/am/am.h"
#include "core/hle/service/fs/archive.h"
#include "core/hle/service/service.h"
#include "core/hw/aes/key.h"
#include "core/loader/loader.h"
#include "core/loader/smdh.h"
#include "core/perf_stats.h"
#include "input_common/main.h"
#include "video_core/gpu.h"
#include "video_core/renderer_base.h"

@implementation CtrTitle
@end
@implementation CtrPerf
@end

namespace {

std::atomic<bool> g_buttons[Settings::NativeButton::NumButtons];
std::atomic<float> g_axes[4]; // circle pad x, y, c-stick x, y

class Button final : public Input::ButtonDevice {
public:
    explicit Button(int index) : index(index) {}
    bool GetStatus() const override {
        return index >= 0 && index < Settings::NativeButton::NumButtons && g_buttons[index].load();
    }

private:
    int index;
};

class ButtonFactory final : public Input::Factory<Input::ButtonDevice> {
public:
    std::unique_ptr<Input::ButtonDevice> Create(const Common::ParamPackage& params) override {
        return std::make_unique<Button>(params.Get("button", 0));
    }
};

class Stick final : public Input::AnalogDevice {
public:
    explicit Stick(int index) : index(index) {}
    std::tuple<float, float> GetStatus() const override {
        return {g_axes[index * 2].load(), g_axes[index * 2 + 1].load()};
    }

private:
    int index;
};

class StickFactory final : public Input::Factory<Input::AnalogDevice> {
public:
    std::unique_ptr<Input::AnalogDevice> Create(const Common::ParamPackage& params) override {
        return std::make_unique<Stick>(params.Get("stick", 0));
    }
};

class Window final : public Frontend::EmuWindow {
public:
    Window(CAMetalLayer* layer, bool secondary, int width, int height) : EmuWindow(secondary) {
        window_info.type = Frontend::WindowSystemType::MacOS;
        window_info.render_surface = (__bridge void*)layer;
        window_info.render_surface_scale = 1.0f;
        Resize(width, height);
    }
    void PollEvents() override {}
    void Resize(int width, int height) {
        UpdateCurrentFramebufferLayout(std::max(width, 1), std::max(height, 1), false);
    }
};

std::mutex g_lock;
std::unique_ptr<Window> g_top, g_bottom;
std::thread g_thread;
std::atomic<bool> g_running{false}, g_stop{false}, g_paused{false};
std::atomic<int> g_pendingResize{0};
std::string g_userDir;
bool g_started = false;

void ConfigureInput() {
    auto& p = Settings::values.current_input_profile;
    for (int i = 0; i < Settings::NativeButton::NumButtons; i++)
        p.buttons[i] = fmt::format("engine:iridia,button:{}", i);
    p.analogs[Settings::NativeAnalog::CirclePad] = "engine:iridia,stick:0";
    p.analogs[Settings::NativeAnalog::CStick] = "engine:iridia,stick:1";
    p.touch_device = "engine:emu_window";
    p.motion_device = "engine:motion_emu";
}

void ConfigureCore() {
    for (const auto& module : Service::service_module_map)
        Settings::values.lle_modules.emplace(module.name, false);
    Settings::values.use_cpu_jit = false;
    Settings::values.use_fastinterp = true;
    Settings::values.use_shader_jit = false;
    Settings::values.use_hw_shader = true;
    Settings::values.graphics_api = Settings::GraphicsAPI::Vulkan;
    // Off: worker-thread pipelines cost about 5% speed on an iPhone 16 Pro Max in 3D Land (Dec 11 A/B).
    const char* async = std::getenv("IRIDIA_3DS_ASYNC_SHADERS");
    Settings::values.async_shader_compilation = async && std::strcmp(async, "on") == 0;
    Settings::values.resolution_factor = 1;
    Settings::values.layout_option = Settings::LayoutOption::SeparateWindows;
    Settings::values.use_vsync = true;
    Settings::values.frame_limit = 100;
    Settings::values.output_type = AudioCore::SinkType::IOS;
    ConfigureInput();
}

void RunThread() {
    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
    auto& system = Core::System::GetInstance();
    while (!g_stop.load()) {
        if (int r = g_pendingResize.exchange(0)) {
            if (r & 1)
                system.GPU().Renderer().NotifySurfaceChanged(false);
            if (r & 2)
                system.GPU().Renderer().NotifySurfaceChanged(true);
        }
        if (g_paused.load()) {
            std::this_thread::sleep_for(std::chrono::milliseconds(16));
            continue;
        }
        const auto result = system.RunLoop();
        if (result != Core::System::ResultStatus::Success && result != Core::System::ResultStatus::ShutdownRequested)
            break;
        if (result == Core::System::ResultStatus::ShutdownRequested)
            break;
    }
    system.Shutdown();
    g_running = false;
}

} // namespace

@implementation CtrBridge

+ (void)startWithUserDir:(NSString *)userDir {
    std::lock_guard lock(g_lock);
    if (g_started)
        return;
    g_started = true;
    g_userDir = userDir.UTF8String;
    if (!g_userDir.empty() && g_userDir.back() != '/')
        g_userDir += '/';
    FileUtil::SetUserPath(g_userDir);
    Common::Log::Filter filter(Common::Log::Level::Warning);
    Common::Log::Initialize();
    Common::Log::SetGlobalFilter(filter);
    Common::Log::Start();
    Input::RegisterFactory<Input::ButtonDevice>("iridia", std::make_shared<ButtonFactory>());
    Input::RegisterFactory<Input::AnalogDevice>("iridia", std::make_shared<StickFactory>());
    InputCommon::Init();
    ConfigureCore();
}

+ (NSString *)systemDataDir {
    return @(FileUtil::GetUserPath(FileUtil::UserPath::SysDataDir).c_str());
}

+ (BOOL)hasKeys {
    const auto path = FileUtil::GetUserPath(FileUtil::UserPath::SysDataDir) + "aes_keys.txt";
    return FileUtil::Exists(path);
}

+ (nullable CtrTitle *)titleForFile:(NSString *)path {
    auto loader = Loader::GetLoader(path.UTF8String);
    if (!loader)
        return nil;
    CtrTitle* t = [CtrTitle new];
    t.path = path;
    u64 id = 0;
    loader->ReadProgramId(id);
    t.programID = id;
    std::vector<u8> smdh;
    if (loader->ReadIcon(smdh, true) == Loader::ResultStatus::Success && Loader::IsValidSMDH(smdh)) {
        Loader::SMDH s;
        std::memcpy(&s, smdh.data(), sizeof(Loader::SMDH));
        const auto title = s.GetShortTitle(Loader::SMDH::TitleLanguage::English);
        std::u16string u(title.data());
        NSString* name = [[NSString alloc] initWithCharacters:(const unichar*)u.data() length:u.size()];
        t.name = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        const auto icon = s.GetIcon(true);
        NSMutableData* rgba = [NSMutableData dataWithLength:48 * 48 * 4];
        u8* d = (u8*)rgba.mutableBytes;
        for (size_t i = 0; i < icon.size() && i < 48 * 48; i++) {
            const u16 c = icon[i];
            d[i * 4 + 0] = ((c >> 11) & 0x1F) * 255 / 31;
            d[i * 4 + 1] = ((c >> 5) & 0x3F) * 255 / 63;
            d[i * 4 + 2] = (c & 0x1F) * 255 / 31;
            d[i * 4 + 3] = 255;
        }
        t.iconRGBA = rgba;
    }
    if (t.name.length == 0) {
        std::string title;
        if (loader->ReadTitle(title, false) == Loader::ResultStatus::Success && !title.empty())
            t.name = @(title.c_str());
        else
            t.name = path.lastPathComponent.stringByDeletingPathExtension;
    }
    return t;
}

+ (nullable NSString *)installCIA:(NSString *)path {
    switch (Service::AM::InstallCIA(path.UTF8String)) {
    case Service::AM::InstallStatus::Success:
        return nil;
    case Service::AM::InstallStatus::ErrorEncrypted:
        return @"CTR_ENCRYPTED";
    case Service::AM::InstallStatus::ErrorFailedToOpenFile:
    case Service::AM::InstallStatus::ErrorFileNotFound:
        return @"CTR_UNREADABLE";
    default:
        return @"CTR_INSTALL_FAILED";
    }
}

+ (uint64_t)programIDOfCIA:(NSString *)path {
    auto infos = Service::AM::GetCIAInfos(path.UTF8String);
    return infos.Failed() ? 0 : infos.Unwrap().first.tid;
}

+ (BOOL)isCIAInstalled:(NSString *)path {
    auto infos = Service::AM::GetCIAInfos(path.UTF8String);
    if (infos.Failed())
        return NO;
    return Service::AM::TitleContentExists(Service::FS::MediaType::SDMC, infos.Unwrap().first.tid, 0);
}

+ (NSArray<CtrTitle *> *)installedTitles {
    NSMutableArray* out = [NSMutableArray array];
    const std::string base = Service::AM::GetMediaTitlePath(Service::FS::MediaType::SDMC) + "00040000/";
    NSArray* dirs = [NSFileManager.defaultManager contentsOfDirectoryAtPath:@(base.c_str()) error:nil];
    for (NSString* low in dirs) {
        unsigned long long l = 0;
        if (low.length != 8 || ![[NSScanner scannerWithString:low] scanHexLongLong:&l])
            continue;
        const u64 tid = (0x00040000ull << 32) | l;
        if (!Service::AM::TitleContentExists(Service::FS::MediaType::SDMC, tid, 0))
            continue;
        const auto content = Service::AM::GetTitleContentPath(Service::FS::MediaType::SDMC, tid);
        if (CtrTitle* t = [self titleForFile:@(content.c_str())])
            [out addObject:t];
    }
    return out;
}

+ (nullable NSString *)launch:(NSString *)path
                          top:(CAMetalLayer *)top topWidth:(int)tw topHeight:(int)th
                       bottom:(CAMetalLayer *)bottom bottomWidth:(int)bw bottomHeight:(int)bh {
    std::lock_guard lock(g_lock);
    if (g_running.load())
        return @"A game is already running.";
    HW::AES::InitKeys(true);
    ConfigureCore();
    g_top = std::make_unique<Window>(top, false, tw, th);
    g_bottom = std::make_unique<Window>(bottom, true, bw, bh);
    auto& system = Core::System::GetInstance();
    // Games that ask for a Mii or for text get the core's stand-in answers (the standard Mii, the default text)
    // instead of stopping on a missing handler.
    system.RegisterMiiSelector(std::make_shared<Frontend::DefaultMiiSelector>());
    system.RegisterSoftwareKeyboard(std::make_shared<Frontend::DefaultKeyboard>(system));
    const auto r = system.Load(*g_top, path.UTF8String, g_bottom.get());
    if (r != Core::System::ResultStatus::Success) {
        g_top.reset();
        g_bottom.reset();
        switch (r) {
        case Core::System::ResultStatus::ErrorLoader_ErrorEncrypted:
            return @"CTR_ENCRYPTED";
        case Core::System::ResultStatus::ErrorLoader_ErrorInvalidFormat:
            return @"CTR_INVALID";
        case Core::System::ResultStatus::ErrorLoader_ErrorGbaTitle:
            return @"CTR_GBA";
        case Core::System::ResultStatus::ErrorSystemFiles:
            return @"CTR_SYSTEM_FILES";
        default:
            return [NSString stringWithFormat:@"CTR_FAILED %d", (int)r];
        }
    }
    for (auto& b : g_buttons)
        b = false;
    for (auto& a : g_axes)
        a = 0.0f;
    g_stop = false;
    g_paused = false;
    g_running = true;
    g_thread = std::thread(RunThread);
    return nil;
}

+ (BOOL)isRunning {
    return g_running.load();
}

+ (void)stop {
    std::lock_guard lock(g_lock);
    g_stop = true;
    if (g_thread.joinable())
        g_thread.join();
    g_top.reset();
    g_bottom.reset();
}

+ (void)setPaused:(BOOL)paused {
    g_paused = paused;
}

+ (void)setFastForward:(BOOL)on {
    Settings::values.frame_limit = on ? 0.0 : 100.0;
}

+ (void)resizeTopWidth:(int)width height:(int)height {
    if (g_top) {
        g_top->Resize(width, height);
        g_pendingResize |= 1;
    }
}

+ (void)resizeBottomWidth:(int)width height:(int)height {
    if (g_bottom) {
        g_bottom->Resize(width, height);
        g_pendingResize |= 2;
    }
}

+ (void)setButton:(CtrButton)button pressed:(BOOL)pressed {
    if (button >= 0 && button < Settings::NativeButton::NumButtons)
        g_buttons[button] = pressed;
}

+ (void)setCirclePadX:(float)x y:(float)y {
    g_axes[0] = std::clamp(x, -1.0f, 1.0f);
    g_axes[1] = std::clamp(y, -1.0f, 1.0f);
}

+ (void)setCStickX:(float)x y:(float)y {
    g_axes[2] = std::clamp(x, -1.0f, 1.0f);
    g_axes[3] = std::clamp(y, -1.0f, 1.0f);
}

+ (void)touchAtX:(float)x y:(float)y {
    if (!g_bottom)
        return;
    const auto& l = g_bottom->GetFramebufferLayout();
    const auto& r = l.bottom_screen;
    const float px = r.left + std::clamp(x, 0.0f, 1.0f) * (r.right - r.left - 1);
    const float py = r.top + std::clamp(y, 0.0f, 1.0f) * (r.bottom - r.top - 1);
    g_bottom->TouchPressed((unsigned)std::lround(px), (unsigned)std::lround(py));
}

+ (void)touchEnded {
    if (g_bottom)
        g_bottom->TouchReleased();
}

+ (void)saveStateSlot:(int)slot {
    if (g_running.load())
        Core::System::GetInstance().SendSignal(Core::System::Signal::Save, (u32)slot);
}

+ (void)loadStateSlot:(int)slot {
    if (g_running.load())
        Core::System::GetInstance().SendSignal(Core::System::Signal::Load, (u32)slot);
}

+ (nullable NSString *)stateFileForSlot:(int)slot {
    if (!g_running.load())
        return nil;
    u64 id = 0;
    Core::System::GetInstance().GetAppLoader().ReadProgramId(id);
    return @(fmt::format("{}{:016X}.{:02d}.cst", FileUtil::GetUserPath(FileUtil::UserPath::StatesDir), id, slot).c_str());
}

+ (void)screenshot:(void (^)(NSData* _Nullable))done {
    if (!g_running.load() || !Core::System::GetInstance().IsPoweredOn()) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil); });
        return;
    }
    const auto layout = Layout::DefaultFrameLayout(Core::kScreenTopWidth, Core::kScreenTopHeight * 2, false, false);
    auto pixels = std::make_shared<std::vector<u8>>(static_cast<size_t>(layout.width) * layout.height * 4);
    const u32 w = layout.width, h = layout.height;
    Core::System::GetInstance().GPU().Renderer().RequestScreenshot(
        pixels->data(),
        [pixels, w, h, done](bool invert_y) {
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            CGContextRef ctx = CGBitmapContextCreate(pixels->data(), w, h, 8, w * 4, space,
                                                     kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
            CGImageRef raw = ctx ? CGBitmapContextCreateImage(ctx) : nullptr;
            NSData* png = nil;
            if (raw) {
                UIImage* image = [UIImage imageWithCGImage:raw];
                if (invert_y) {
                    UIGraphicsImageRendererFormat* f = [UIGraphicsImageRendererFormat preferredFormat];
                    f.scale = 1;
                    UIGraphicsImageRenderer* r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:f];
                    image = [r imageWithActions:^(UIGraphicsImageRendererContext* c) {
                        CGContextDrawImage(c.CGContext, CGRectMake(0, 0, w, h), raw);
                    }];
                }
                png = UIImagePNGRepresentation(image);
                CGImageRelease(raw);
            }
            if (ctx)
                CGContextRelease(ctx);
            CGColorSpaceRelease(space);
            dispatch_async(dispatch_get_main_queue(), ^{ done(png); });
        },
        layout);
}

+ (CtrPerf *)perf {
    CtrPerf* p = [CtrPerf new];
    if (g_running.load()) {
        auto& system = Core::System::GetInstance();
        const auto s = system.GetAndResetPerfStats();
        p.fps = (float)s.game_fps;
        p.speed = (float)s.emulation_speed;
        p.frames = system.GetTotalSystemFrames();
    }
    return p;
}

@end
