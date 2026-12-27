#include "edge0_runtime.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

#if defined(_WIN32)
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  ifndef NOMINMAX
#    define NOMINMAX
#  endif
#  include <windows.h>
#  if defined(FASTEL_HAVE_VULKAN)
#    include <vulkan/vulkan.h>
#  endif
#elif defined(__linux__) || defined(__ANDROID__)
#  include <sched.h>
#  include <unistd.h>
#endif

namespace fastel {

namespace {
constexpr size_t MB = 1024ull * 1024ull;
constexpr size_t GiB = 1024ull * MB;
}

int32_t edge0_physical_cores() {
#if defined(_WIN32)
    DWORD len = 0;
    GetLogicalProcessorInformationEx(RelationProcessorCore, nullptr, &len);
    if (len > 0) {
        std::vector<unsigned char> buf(len);
        if (GetLogicalProcessorInformationEx(
                RelationProcessorCore,
                reinterpret_cast<PSYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX>(buf.data()),
                &len)) {
            int32_t count = 0;
            size_t off = 0;
            while (off + sizeof(SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX) <= len) {
                const auto * info =
                    reinterpret_cast<const SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX *>(
                        buf.data() + off);
                if (info->Relationship == RelationProcessorCore) ++count;
                if (info->Size == 0) break;
                off += info->Size;
            }
            if (count > 0) return count;
        }
    }
    const DWORD cpus = GetActiveProcessorCount(ALL_PROCESSOR_GROUPS);
    return cpus > 0 ? static_cast<int32_t>(cpus) : 1;
#elif defined(__ANDROID__)
    // big.LITTLE phones: running llama.cpp on the little efficiency cores
    // slows token generation down. Pick the performance cluster (cores whose
    // max frequency is within 25% of the fastest core) instead of all CPUs.
    long max_freq = 0;
    long freqs[64];
    int n = 0;
    for (int i = 0; i < 64; ++i) {
        char path[128];
        std::snprintf(path, sizeof(path),
                      "/sys/devices/system/cpu/cpu%d/cpufreq/cpuinfo_max_freq", i);
        FILE * f = std::fopen(path, "r");
        if (!f) continue;
        long khz = 0;
        if (std::fscanf(f, "%ld", &khz) == 1 && khz > 0) {
            freqs[n++] = khz;
            if (khz > max_freq) max_freq = khz;
        }
        std::fclose(f);
    }
    if (max_freq > 0 && n > 0) {
        int big = 0;
        for (int i = 0; i < n; ++i) {
            if (freqs[i] * 4 >= max_freq * 3) ++big;
        }
        if (big <= 0) big = n;
        if (big > 6) big = 6;
        if (big >= 2) return static_cast<int32_t>(big);
    }
    const long hw = sysconf(_SC_NPROCESSORS_ONLN);
    cpu_set_t set;
    CPU_ZERO(&set);
    if (sched_getaffinity(0, sizeof(set), &set) == 0) {
        const int cores = CPU_COUNT(&set);
        if (cores > 0) return static_cast<int32_t>(std::min(cores, 4));
    }
    return hw > 0 ? static_cast<int32_t>(std::min<long>(hw, 4)) : 1;
#elif defined(__linux__)
    const long n = sysconf(_SC_NPROCESSORS_ONLN);
    cpu_set_t set;
    CPU_ZERO(&set);
    if (sched_getaffinity(0, sizeof(set), &set) == 0) {
        const int cores = CPU_COUNT(&set);
        if (cores > 0) return static_cast<int32_t>(cores);
    }
    return n > 0 ? static_cast<int32_t>(n) : 1;
#else
    const unsigned hc = std::thread::hardware_concurrency();
    return hc > 0 ? static_cast<int32_t>(hc) : 1;
#endif
}

size_t edge0_auto_working_set_bytes(size_t total_ram,
                                    size_t dense_bytes,
                                    size_t expert_bytes,
                                    size_t kv_bytes) {
    // Edge0's low-RAM tiers: keep the active footprint near 1 GiB on 8B MoE.
    // The extra headroom covers KV cache + compute buffers + app overhead.
    size_t cap_mb = 2048;
    if (total_ram >= 32 * GiB) cap_mb = 3072;
    else if (total_ram >= 20 * GiB) cap_mb = 2560;
    else if (total_ram >= 12 * GiB) cap_mb = 2048;
    else if (total_ram >= 8 * GiB) cap_mb = 1536;
    else cap_mb = 1024;

    size_t budget = cap_mb * MB;
    // Never squeeze below what the resident dense weights + KV + activations
    // need, otherwise every token faults its attention weights too.
    const size_t resident = dense_bytes + kv_bytes + 384 * MB;
    const bool is_moe = expert_bytes > 0;
    if (resident > budget) budget = resident;
    // Dense models have no streamable experts: allow the whole file plus
    // scratch space when the device has room for it.
    if (!is_moe) {
        const size_t dense = dense_bytes + kv_bytes + 512 * MB;
        if (dense > budget) budget = dense;
    }

    // Leave the OS and the rest of the user's session room to breathe.
    const size_t ceiling = static_cast<size_t>(static_cast<double>(total_ram) * 0.70);
    if (total_ram > 0 && budget > ceiling) budget = ceiling;
    if (budget < 512 * MB) budget = 512 * MB;
    return budget;
}

bool edge0_apply_working_set_budget(size_t bytes, char * err, size_t err_len) {
    if (bytes == 0) {
        if (err && err_len) err[0] = '\0';
        return false;
    }
#if defined(_WIN32)
    const SIZE_T budget = static_cast<SIZE_T>(bytes);
    SIZE_T cur_min = 0, cur_max = 0;
    DWORD cur_flags = 0;
    // Same Edge0 contract: soft floor = 12.5 % so the process keeps a nucleus
    // resident, hard max = budget so the OS trims mmap'd cold experts at once.
    SIZE_T want_min = budget / 8;
    if (GetProcessWorkingSetSizeEx(GetCurrentProcess(), &cur_min, &cur_max, &cur_flags) &&
        cur_max) {
        if (want_min > cur_min) want_min = cur_min < budget ? cur_min : budget;
    }
    if (!SetProcessWorkingSetSizeEx(
            GetCurrentProcess(), want_min, budget,
            QUOTA_LIMITS_HARDWS_MIN_DISABLE | QUOTA_LIMITS_HARDWS_MAX_ENABLE)) {
        const DWORD e = GetLastError();
        if (err && err_len) {
            std::snprintf(err, err_len,
                          "SetProcessWorkingSetSizeEx failed err=%lu (budget %llu MB)",
                          static_cast<unsigned long>(e),
                          static_cast<unsigned long long>(budget / MB));
        }
        return false;
    }
    if (err && err_len) err[0] = '\0';
    return true;
#elif defined(__linux__) || defined(__ANDROID__)
    // Linux/Android rely on mmap reclaim + MADV_RANDOM; a cgroup memory.max is
    // the analogous hard cap and is owned by the OS/app container.
    (void) bytes;
    if (err && err_len) err[0] = '\0';
    return false;
#else
    (void) bytes;
    if (err && err_len) err[0] = '\0';
    return false;
#endif
}

bool edge0_clear_working_set_budget(char * err, size_t err_len) {
#if defined(_WIN32)
    SIZE_T cur_min = 0, cur_max = 0;
    DWORD flags = 0;
    if (!GetProcessWorkingSetSizeEx(GetCurrentProcess(), &cur_min, &cur_max, &flags)) {
        if (err && err_len) std::snprintf(err, err_len, "GetProcessWorkingSetSizeEx failed err=%lu", GetLastError());
        return false;
    }
    if (!(flags & QUOTA_LIMITS_HARDWS_MAX_ENABLE)) {
        if (err && err_len) err[0] = '\0';
        return true;
    }
    if (!SetProcessWorkingSetSizeEx(GetCurrentProcess(), cur_min, cur_max,
            QUOTA_LIMITS_HARDWS_MIN_DISABLE | QUOTA_LIMITS_HARDWS_MAX_DISABLE)) {
        if (err && err_len) {
            std::snprintf(err, err_len, "clear working-set cap failed err=%lu", GetLastError());
        }
        return false;
    }
    if (err && err_len) err[0] = '\0';
    return true;
#else
    (void) err; (void) err_len;
    return true;
#endif
}

size_t edge0_current_working_set_limit() {
#if defined(_WIN32)
    SIZE_T cur_min = 0, cur_max = 0;
    DWORD flags = 0;
    if (GetProcessWorkingSetSizeEx(GetCurrentProcess(), &cur_min, &cur_max, &flags) &&
        (flags & QUOTA_LIMITS_HARDWS_MAX_ENABLE)) {
        return static_cast<size_t>(cur_max);
    }
#endif
    return 0;
}

void edge0_select_discrete_gpu() {
#if defined(FASTEL_HAVE_VULKAN) && defined(_WIN32)
    if (std::getenv("GGML_VK_VISIBLE_DEVICES") != nullptr) return;
    HMODULE vk = LoadLibraryA("vulkan-1.dll");
    if (!vk) return;

    auto pCreateInstance = reinterpret_cast<PFN_vkCreateInstance>(
        GetProcAddress(vk, "vkCreateInstance"));
    auto pDestroyInstance = reinterpret_cast<PFN_vkDestroyInstance>(
        GetProcAddress(vk, "vkDestroyInstance"));
    auto pEnumerate = reinterpret_cast<PFN_vkEnumeratePhysicalDevices>(
        GetProcAddress(vk, "vkEnumeratePhysicalDevices"));
    auto pGetProps = reinterpret_cast<PFN_vkGetPhysicalDeviceProperties>(
        GetProcAddress(vk, "vkGetPhysicalDeviceProperties"));
    if (!pCreateInstance || !pDestroyInstance || !pEnumerate || !pGetProps) {
        FreeLibrary(vk);
        return;
    }

    VkApplicationInfo app{};
    app.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO;
    app.pApplicationName = "FastLLM";
    app.applicationVersion = VK_MAKE_VERSION(0, 3, 0);
    app.pEngineName = "FastelCore";
    app.engineVersion = VK_MAKE_VERSION(0, 3, 0);
    app.apiVersion = VK_API_VERSION_1_1;

    VkInstanceCreateInfo ci{};
    ci.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO;
    ci.pApplicationInfo = &app;

    VkInstance inst = VK_NULL_HANDLE;
    if (pCreateInstance(&ci, nullptr, &inst) != VK_SUCCESS || inst == VK_NULL_HANDLE) {
        FreeLibrary(vk);
        return;
    }

    uint32_t count = 0;
    if (pEnumerate(inst, &count, nullptr) == VK_SUCCESS && count > 0 && count <= 32) {
        std::vector<VkPhysicalDevice> devs(count);
        if (pEnumerate(inst, &count, devs.data()) == VK_SUCCESS) {
            int best = -1;
            for (uint32_t i = 0; i < count; ++i) {
                VkPhysicalDeviceProperties props{};
                pGetProps(devs[i], &props);
                if (props.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) {
                    best = static_cast<int>(i);
                    break;
                }
            }
            if (best >= 0) {
                const std::string val = std::to_string(best);
                _putenv_s("GGML_VK_VISIBLE_DEVICES", val.c_str());
            }
        }
    }
    pDestroyInstance(inst, nullptr);
    FreeLibrary(vk);
#else
    // Non-Vulkan builds are CPU-only.
#endif
}

} // namespace fastel
