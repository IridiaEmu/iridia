// Copyright 2026 Iridia
// Licensed under GPLv2 or any later version

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <set>
#include <memory>
#include <string>
#include <vector>
#include <pthread.h>
#include <lodepng.h>
#include "common/file_util.h"
#include "common/logging/backend.h"
#include "common/logging/filter.h"
#include "common/settings.h"
#include "core/core.h"
#include "core/hle/kernel/kernel.h"
#include "core/hle/kernel/process.h"
#include "core/hle/service/service.h"
#include "core/frontend/applets/mii_selector.h"
#include "core/frontend/applets/swkbd.h"
#include "core/frontend/emu_window.h"
#include "core/frontend/input.h"
#include "core/frontend/framebuffer_layout.h"
#include "core/perf_stats.h"
#include "video_core/gpu.h"
#include "video_core/renderer_software/renderer_software.h"

extern "C" int thread_selfcounts(int type, void* buf, size_t nbytes);

void* IridiaCreateMetalLayer(unsigned width, unsigned height);

namespace {

struct Counts {
    u64 instructions = 0;
    u64 cycles = 0;
};

Counts ThreadCounts() {
    u64 v[2] = {0, 0};
    thread_selfcounts(1, v, sizeof(v));
    return {v[0], v[1]};
}

class HeadlessWindow : public Frontend::EmuWindow {
public:
    explicit HeadlessWindow(bool metal) {
        if (metal) {
            window_info.type = Frontend::WindowSystemType::MacOS;
            window_info.render_surface = IridiaCreateMetalLayer(400, 480);
        } else {
            window_info.type = Frontend::WindowSystemType::Headless;
        }
        UpdateCurrentFramebufferLayout(400, 480);
    }
    void PollEvents() override {}
};

struct Press {
    u64 frame;
    int button; // NativeButton index, or -1..-4 for circle pad up/down/left/right
    u64 length;
};

std::vector<Press> g_presses;
u64 g_frame = 0;

bool Pressed(int button) {
    return std::any_of(g_presses.begin(), g_presses.end(), [button](const Press& p) {
        return p.button == button && g_frame >= p.frame && g_frame < p.frame + p.length;
    });
}

class ScriptButton final : public Input::ButtonDevice {
public:
    explicit ScriptButton(int index) : index(index) {}
    bool GetStatus() const override {
        return Pressed(index);
    }

private:
    int index;
};

class ScriptPad final : public Input::AnalogDevice {
public:
    std::tuple<float, float> GetStatus() const override {
        const float x = (Pressed(-4) ? 1.f : 0.f) - (Pressed(-3) ? 1.f : 0.f);
        const float y = (Pressed(-1) ? 1.f : 0.f) - (Pressed(-2) ? 1.f : 0.f);
        return {x, y};
    }
};

class ScriptButtons final : public Input::Factory<Input::ButtonDevice> {
public:
    std::unique_ptr<Input::ButtonDevice> Create(const Common::ParamPackage& params) override {
        return std::make_unique<ScriptButton>(params.Get("button", 0));
    }
};

class ScriptPads final : public Input::Factory<Input::AnalogDevice> {
public:
    std::unique_ptr<Input::AnalogDevice> Create(const Common::ParamPackage&) override {
        return std::make_unique<ScriptPad>();
    }
};

// --input "frame:name:length,...", name = a b x y up down left right l r start select, or pad_up/down/left/right
void ParseInput(const char* spec) {
    static const char* names[] = {"a", "b", "x", "y", "up", "down", "left", "right", "l", "r", "start", "select"};
    static const char* pads[] = {"pad_up", "pad_down", "pad_left", "pad_right"};
    for (const char* q = spec; *q;) {
        char name[16] = {};
        unsigned long long frame = 0, length = 1;
        if (std::sscanf(q, "%llu:%15[a-z_]:%llu", &frame, name, &length) >= 2) {
            int button = -100;
            for (int i = 0; i < 12; i++)
                if (std::strcmp(name, names[i]) == 0)
                    button = i;
            for (int i = 0; i < 4; i++)
                if (std::strcmp(name, pads[i]) == 0)
                    button = -1 - i;
            if (button != -100)
                g_presses.push_back({frame, button, length});
            else
                std::fprintf(stderr, "unknown input %s\n", name);
        }
        const char* n = std::strchr(q, ',');
        if (!n)
            break;
        q = n + 1;
    }
    Input::RegisterFactory<Input::ButtonDevice>("script", std::make_shared<ScriptButtons>());
    Input::RegisterFactory<Input::AnalogDevice>("script", std::make_shared<ScriptPads>());
    auto& p = Settings::values.current_input_profile;
    for (int i = 0; i < Settings::NativeButton::NumButtons; i++)
        p.buttons[i] = "engine:script,button:" + std::to_string(i);
    p.analogs[Settings::NativeAnalog::CirclePad] = "engine:script";
}

std::set<int> ParseList(const char* q) {
    std::set<int> out;
    while (*q) {
        out.insert(std::atoi(q));
        const char* n = std::strchr(q, ',');
        if (!n)
            break;
        q = n + 1;
    }
    return out;
}

const char* Arg(int argc, char** argv, const char* name, const char* fallback) {
    for (int i = 1; i + 1 < argc; i++)
        if (std::strcmp(argv[i], name) == 0)
            return argv[i + 1];
    return fallback;
}

void SaveShot(Core::System& system, const std::string& path) {
    auto* sw = dynamic_cast<SwRenderer::RendererSoftware*>(&system.GPU().Renderer());
    const u32 w = 400, h = 480;
    if (!sw) {
        auto data = std::make_shared<std::vector<u8>>(w * h * 4);
        system.GPU().Renderer().RequestScreenshot(
            data->data(),
            [data, path, w, h](bool flip) {
                std::vector<u8> out(w * h * 4);
                for (u32 y = 0; y < h; y++)
                    for (u32 x = 0; x < w; x++) {
                        const u8* p = data->data() + ((flip ? h - 1 - y : y) * w + x) * 4;
                        u8* d = out.data() + (y * w + x) * 4;
                        d[0] = p[2], d[1] = p[1], d[2] = p[0], d[3] = 255;
                    }
                lodepng::encode(path, out, w, h);
            },
            Layout::FrameLayoutFromResolutionScale(1, false));
        return;
    }
    std::vector<u8> out(w * h * 4, 0);
    auto blit = [&](VideoCore::ScreenId id, u32 x0, u32 y0) {
        const auto& info = sw->Screen(id);
        const u32 cols = info.height, rows = info.width;
        for (u32 r = 0; r < rows && y0 + r < h; r++)
            for (u32 c = 0; c < cols && x0 + c < w; c++) {
                const u8* p = info.pixels.data() + (r * cols + c) * 4;
                u8* d = out.data() + ((y0 + r) * w + x0 + c) * 4;
                d[0] = p[0], d[1] = p[1], d[2] = p[2], d[3] = 255;
            }
    };
    blit(VideoCore::ScreenId::TopLeft, 0, 0);
    blit(VideoCore::ScreenId::Bottom, 40, 240);
    lodepng::encode(path, out, w, h);
}

} // namespace

int main(int argc, char** argv) {
    if (argc < 2) {
        std::fprintf(stderr, "usage: iridia_headless <program> [--cpu fast|dyncom] [--gpu sw|vk] [--seconds N]\n");
        return 1;
    }
    const std::string cpu = Arg(argc, argv, "--cpu", "fast");
    const std::string gpu = Arg(argc, argv, "--gpu", "sw");
    const double seconds = std::atof(Arg(argc, argv, "--seconds", "20"));
    const std::string out_dir = Arg(argc, argv, "--out", ".");
    const std::set<int> shots = ParseList(Arg(argc, argv, "--shots", ""));
    // --frames N: stop after N emulated frames (deterministic length; shots via --shotframes, counters from --from)
    const u64 frame_limit = std::strtoull(Arg(argc, argv, "--frames", "0"), nullptr, 10);
    const std::set<int> shot_frames = ParseList(Arg(argc, argv, "--shotframes", ""));
    const u64 count_from = std::strtoull(Arg(argc, argv, "--from", "0"), nullptr, 10);

    if (std::string user = Arg(argc, argv, "--user", ""); !user.empty())
        FileUtil::SetUserPath(user.back() == '/' ? user : user + '/');

    Common::Log::Filter filter(Common::Log::Level::Warning);
    filter.ParseFilterString(Arg(argc, argv, "--log", "*:Warning"));
    Common::Log::Initialize();
    Common::Log::SetGlobalFilter(filter);
    Common::Log::SetColorConsoleBackendEnabled(true);
    Common::Log::Start();

    for (const auto& module : Service::service_module_map)
        Settings::values.lle_modules.emplace(module.name, false);
    Settings::values.use_cpu_jit = false;
    Settings::values.use_fastinterp = cpu == "fast";
    Settings::values.use_shader_jit = false;
    Settings::values.use_hw_shader = std::atoi(Arg(argc, argv, "--hwshader", "1")) != 0;
    Settings::values.async_shader_compilation = std::atoi(Arg(argc, argv, "--async", "1")) != 0;
    Settings::values.graphics_api = gpu == "vk" ? Settings::GraphicsAPI::Vulkan : Settings::GraphicsAPI::Software;
    Settings::values.frame_limit = 0;
    Settings::values.use_vsync = false;
    Settings::values.output_type = AudioCore::SinkType::Null;
    Settings::values.init_clock = Settings::InitClock::FixedTime;
    Settings::values.init_ticks_type = Settings::InitTicks::Fixed;
    Settings::values.deterministic_async_operations = true;
    ParseInput(Arg(argc, argv, "--input", ""));

    HeadlessWindow window(gpu == "vk");
    auto& system = Core::System::GetInstance();
    system.RegisterMiiSelector(std::make_shared<Frontend::DefaultMiiSelector>());
    system.RegisterSoftwareKeyboard(std::make_shared<Frontend::DefaultKeyboard>(system));
    const auto load = system.Load(window, argv[1]);
    if (load != Core::System::ResultStatus::Success) {
        std::fprintf(stderr, "load failed: %d %s\n", static_cast<int>(load), system.GetStatusDetails().c_str());
        return 2;
    }

    pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);

    using Clock = std::chrono::steady_clock;
    const auto start = Clock::now();
    auto next = start + std::chrono::seconds(1);
    const u32 app_id = system.Kernel().GetProcessList().back()->process_id;
    const Counts start_counts = ThreadCounts();
    const u64 start_ticks = system.CoreTiming().GetGlobalTicks();
    Counts last_counts = start_counts;
    u64 last_frames = system.GetTotalSystemFrames();
    u64 last_ticks = system.CoreTiming().GetGlobalTicks();
    u64 sum_frames = 0, sum_instructions = 0, sum_cycles = 0, sum_ticks = 0;
    const int skip = std::atoi(Arg(argc, argv, "--skip", "3"));
    int second = 0;
    Counts from_counts = start_counts;
    while (frame_limit || std::chrono::duration<double>(Clock::now() - start).count() < seconds) {
        const u64 frame = system.GetTotalSystemFrames();
        if (frame != g_frame) {
            g_frame = frame;
            if (frame == count_from)
                from_counts = ThreadCounts();
            if (shot_frames.count(static_cast<int>(frame)))
                SaveShot(system, out_dir + "/frame_" + std::to_string(frame) + ".png");
            if (frame_limit && frame >= frame_limit) {
                const Counts c = ThreadCounts();
                const u64 n = frame - count_from;
                std::printf("FRAMES from=%llu to=%llu host_instr=%llu host_cycles=%llu instr/frame=%.0f cycles/frame=%.0f "
                            "wall=%.3f\n",
                            (unsigned long long)count_from, (unsigned long long)frame,
                            (unsigned long long)(c.instructions - from_counts.instructions),
                            (unsigned long long)(c.cycles - from_counts.cycles),
                            double(c.instructions - from_counts.instructions) / n,
                            double(c.cycles - from_counts.cycles) / n,
                            std::chrono::duration<double>(Clock::now() - start).count());
                break;
            }
        }
        const auto result = system.RunLoop();
        if (result != Core::System::ResultStatus::Success) {
            std::fprintf(stderr, "stopped: %d %s\n", static_cast<int>(result), system.GetStatusDetails().c_str());
            break;
        }
        const auto& procs = system.Kernel().GetProcessList();
        const bool app_running = std::any_of(procs.begin(), procs.end(), [app_id](const auto& p) {
            return p->process_id == app_id;
        });
        if (!app_running) {
            const Counts c = ThreadCounts();
            const double wall = std::chrono::duration<double>(Clock::now() - start).count();
            const u64 ticks = system.CoreTiming().GetGlobalTicks() - start_ticks;
            std::printf("EXIT wall=%.4f host_instr=%llu host_cycles=%llu guest_ticks=%llu guestMHz=%.2f\n", wall,
                        (unsigned long long)(c.instructions - start_counts.instructions),
                        (unsigned long long)(c.cycles - start_counts.cycles), (unsigned long long)ticks,
                        ticks / 1e6 / wall);
            break;
        }
        if (Clock::now() >= next) {
            const auto s = system.GetAndResetPerfStats();
            const Counts c = ThreadCounts();
            const u64 frames = system.GetTotalSystemFrames();
            const u64 ticks = system.CoreTiming().GetGlobalTicks();
            const u64 df = frames - last_frames, di = c.instructions - last_counts.instructions,
                      dc = c.cycles - last_counts.cycles, dt = ticks - last_ticks;
            last_counts = c, last_frames = frames, last_ticks = ticks;
            if (++second > skip)
                sum_frames += df, sum_instructions += di, sum_cycles += dc, sum_ticks += dt;
            std::printf("t=%d fps=%.2f vblank=%.2f speed=%.3f gpu=%.2fms svc=%.2fms guestMHz=%.1f instr/frame=%.0f cycles/frame=%.0f\n",
                        second, s.game_fps, s.system_fps, s.emulation_speed, s.time_gpu * 1000.0,
                        s.time_hle_svc * 1000.0, dt / 1e6, df ? double(di) / df : 0.0, df ? double(dc) / df : 0.0);
            std::fflush(stdout);
            if (shots.count(second))
                SaveShot(system, out_dir + "/shot_" + std::to_string(second) + ".png");
            next += std::chrono::seconds(1);
        }
    }
    if (sum_frames)
        std::printf("RESULT frames=%llu instr/frame=%.0f cycles/frame=%.0f guestMHz=%.2f\n", (unsigned long long)sum_frames,
                    double(sum_instructions) / sum_frames, double(sum_cycles) / sum_frames,
                    sum_ticks / 1e6 / std::max(1, second - skip));
    system.Shutdown();
    Common::Log::Stop();
    return 0;
}
