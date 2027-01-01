/*
 * FastelCore — public C ABI
 *
 * This is the only interface between the Flutter app and the inference engine.
 * It is intentionally small, stable and C-compatible (no C++ types, no STL).
 *
 * Threading: an engine instance must only be used from one thread at a time.
 * `fastel_chat` blocks until generation finishes or `fastel_cancel` is called
 * from another thread.
 */
#ifndef FASTEL_H
#define FASTEL_H

#include <stddef.h>
#include <stdint.h>

#if defined(_WIN32)
#  if defined(FASTEL_SHARED_EXPORT)
#    define FASTEL_API __declspec(dllexport)
#  elif defined(FASTEL_STATIC)
#    define FASTEL_API
#  else
#    define FASTEL_API __declspec(dllimport)
#  endif
#elif defined(__GNUC__) || defined(__clang__)
#  define FASTEL_API __attribute__((visibility("default")))
#else
#  define FASTEL_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define FASTEL_ABI_VERSION 3

typedef struct fastel_engine fastel_engine;

typedef enum {
    FASTEL_OK = 0,
    FASTEL_ERR_INVALID_ARG = 1,
    FASTEL_ERR_IO = 2,
    FASTEL_ERR_MODEL = 3,
    FASTEL_ERR_OOM = 4,
    FASTEL_ERR_CONTEXT = 5,
    FASTEL_ERR_CANCELLED = 6,
    FASTEL_ERR_UNSUPPORTED = 7,
    FASTEL_ERR_INTERNAL = 8
} fastel_status;

typedef enum {
    FASTEL_KV_AUTO = -1, /* resolved to f16 for interactive contexts */
    FASTEL_KV_F16 = 0,
    FASTEL_KV_Q8_0 = 1,
    FASTEL_KV_Q4_0 = 2
} fastel_kv_type;

typedef enum {
    FASTEL_LOG_DEBUG = 0,
    FASTEL_LOG_INFO = 1,
    FASTEL_LOG_WARN = 2,
    FASTEL_LOG_ERROR = 3
} fastel_log_level;

/* ------------------------------------------------------------------------- */
/* Configuration                                                             */
/* ------------------------------------------------------------------------- */

typedef struct {
    int32_t abi_version;      /* set to FASTEL_ABI_VERSION */
    int32_t n_threads;        /* 0 = auto (physical cores - 1) */
    int32_t n_gpu_layers;     /* -1 = auto, 0 = CPU only, N = offload N layers */
    int32_t n_ctx;            /* 0 = auto-fit */
    int32_t n_batch;          /* 0 = 512 */
    int32_t n_ubatch;         /* 0 = 128 */
    int32_t use_mmap;         /* 1 = default */
    int32_t use_mlock;        /* 0 = default (never on mobile) */
    int32_t flash_attn;       /* -1 = auto, 0 = off, 1 = on */
    int32_t kv_type;          /* -1 = auto (f16), 0 = f16, 1 = q8_0, 2 = q4_0 */
    int32_t n_cpu_moe;        /* -1 = auto, 0 = all on GPU, N = first N layers on CPU */
    int32_t seed;             /* -1 = random */
    size_t  hot_expert_bytes; /* Tier-1 budget, 0 = auto */
    int32_t memory_budget_mb; /* working-set cap: 0 = auto (only extreme RAM pressure), -1 = off, N = MB */
    int32_t reuse_cache;      /* 1 = reuse KV prefix across turns (faster chat) */
    int32_t thinking;         /* -1 = model default, 0 = off (fast), 1 = on */
    int32_t moe_cache_mb;     /* MoE VRAM expert cache: 0 = auto (host experts + GPU), -1 = off, N = MiB */
    float   moe_cache_cpu_share; /* 0..1 share of MoE cache misses computed on CPU */
    int32_t spec_ngram;       /* 0 = off, N > 0 = n-gram self-speculative decode with max N draft tokens */
} fastel_config;

typedef struct {
    /* model facts (read from GGUF, no weights loaded) */
    char     arch[64];
    int32_t  n_layer;
    int32_t  n_embd;
    int32_t  n_head;
    int32_t  n_head_kv;
    int32_t  n_expert;
    int32_t  n_expert_used;
    int32_t  n_ctx_train;
    size_t   file_bytes;
    size_t   dense_bytes;   /* non-expert tensors */
    size_t   expert_bytes;  /* all ffn_*_exps tensors */

    /* resolved plan */
    int32_t  n_ctx;
    int32_t  n_gpu_layers;
    int32_t  n_cpu_moe;
    size_t   hot_expert_bytes;
    int32_t  full_residency; /* 1 = whole model fits in RAM */
} fastel_model_info;

typedef struct {
    const char *role;    /* "system" | "user" | "assistant" | "tool" */
    const char *content; /* UTF-8, NUL-terminated */
} fastel_message;

typedef struct {
    float   temperature;
    float   top_p;
    float   min_p;
    float   repeat_penalty;
    int32_t top_k;
    int32_t max_tokens;  /* 0 = until EOS */
    int32_t seed;
} fastel_sampling;

typedef struct {
    double ttft_ms;        /* time to first token */
    double decode_tps;     /* tokens / second after first token */
    double prefill_tps;    /* prompt tokens / second */
    int32_t n_prompt;
    int32_t n_generated;
    size_t  rss_peak_bytes;
    double  hot_hit_rate;  /* 0..1, Tier-1 hit rate (Phase 2) */
} fastel_bench;

/* ------------------------------------------------------------------------- */
/* Callbacks                                                                 */
/* ------------------------------------------------------------------------- */

/* Called for every generated token piece. `piece` is UTF-8 and NOT
 * NUL-terminated; use `len`. Return 0 to continue, non-zero to stop. */
typedef int (*fastel_token_cb)(const char *piece, int32_t len, void *user);

typedef void (*fastel_log_cb)(int32_t level, const char *msg, void *user);

/* ------------------------------------------------------------------------- */
/* Lifecycle                                                                 */
/* ------------------------------------------------------------------------- */

FASTEL_API const char *fastel_version(void);

FASTEL_API fastel_engine *fastel_create(const fastel_config *cfg,
                                        fastel_log_cb log_cb,
                                        void *log_user);

FASTEL_API void fastel_destroy(fastel_engine *e);

/* ------------------------------------------------------------------------- */
/* Model inspection & planning                                               */
/* ------------------------------------------------------------------------- */

/* Reads only the GGUF header. Fast (ms), no weights touched. */
FASTEL_API int fastel_probe(const char *path, fastel_model_info *out);

/* Fills `out` with the plan (context, GPU layers, MoE placement, hot budget).
 * Pass the same config you intend to load with; `out` is also usable as input
 * to `fastel_load`. */
FASTEL_API int fastel_plan(const char *path,
                           const fastel_config *in,
                           fastel_model_info *out);

/* ------------------------------------------------------------------------- */
/* Inference                                                                 */
/* ------------------------------------------------------------------------- */

FASTEL_API int fastel_load(fastel_engine *e, const char *path);

FASTEL_API int fastel_chat(fastel_engine *e,
                           const fastel_message *msgs,
                           int32_t n_msgs,
                           const fastel_sampling *sampling,
                           fastel_token_cb on_token,
                           void *user);

/* Clears KV cache / conversation state without reloading the model. */
FASTEL_API int fastel_reset(fastel_engine *e);

/* Optional lossless draft-model speculative decoding ("Fastel Turbo").
 * Loads a small draft model sharing the exact vocabulary of the loaded target.
 * The draft proposes up to max_draft_tokens tokens greedily and the target
 * verifies them in one batched pass with its own sampler (no weight approximation).
 * Call AFTER fastel_load. Pass path=NULL or max_draft_tokens<=0 to disable/free.
 * Returns FASTEL_ERR_UNSUPPORTED if vocabularies do not match. */
FASTEL_API int fastel_set_draft_model(fastel_engine *e,
                                      const char *path,
                                      int32_t max_draft_tokens);

/* Cooperative cancellation; safe to call from another thread. */
FASTEL_API void fastel_cancel(fastel_engine *e);

/* Runs a short built-in benchmark (prompt + generation). */
FASTEL_API int fastel_benchmark(fastel_engine *e,
                                int32_t n_predict,
                                fastel_bench *out);

/* Last error for this engine, or NULL. Valid until the next call. */
FASTEL_API const char *fastel_last_error(const fastel_engine *e);

/* ------------------------------------------------------------------------- */
/* Memory telemetry                                                          */
/* ------------------------------------------------------------------------- */

typedef struct {
    size_t rss_bytes;        /* current resident set size */
    size_t hot_bytes;        /* bytes held by the Tier-1 expert pool */
    size_t hot_experts;      /* number of resident expert slots */
    size_t hot_hits;
    size_t hot_misses;
    size_t flash_read_bytes; /* bytes read from cold storage */
    size_t ws_limit_bytes;   /* Edge0 working-set cap in effect, 0 = none */
} fastel_memory;

FASTEL_API int fastel_memory_stats(const fastel_engine *e, fastel_memory *out);

/* ------------------------------------------------------------------------- */
/* Device profile                                                            */
/* ------------------------------------------------------------------------- */

typedef enum {
    FASTEL_PLATFORM_UNKNOWN = 0,
    FASTEL_PLATFORM_ANDROID = 1,
    FASTEL_PLATFORM_WINDOWS = 2,
    FASTEL_PLATFORM_LINUX = 3,
    FASTEL_PLATFORM_MACOS = 4
} fastel_platform;

/* CPU/GPU capability bits. The catalogue uses these to explain *why* a model
 * will run slowly even when it fits in RAM. */
#define FASTEL_FEATURE_AVX2    (1u << 0)
#define FASTEL_FEATURE_AVX512  (1u << 1)
#define FASTEL_FEATURE_DOTPROD (1u << 2) /* ARMv8.2 dot product */
#define FASTEL_FEATURE_I8MM    (1u << 3) /* ARM int8 matrix multiply */
#define FASTEL_FEATURE_SVE2    (1u << 4)
#define FASTEL_FEATURE_METAL   (1u << 5)
#define FASTEL_FEATURE_VULKAN  (1u << 6)

typedef struct {
    size_t   ram_total_bytes;
    size_t   ram_available_bytes;
    size_t   storage_free_bytes; /* free bytes on the volume of `storage_path` */
    int32_t  cpu_cores;
    int32_t  page_size_bytes;
    int32_t  platform;           /* fastel_platform */
    int32_t  sdk_int;            /* Android API level, 0 elsewhere */
    uint32_t features;           /* FASTEL_FEATURE_* */
} fastel_device;

/* Fills `out` with the device profile. `storage_path` may be NULL, in which
 * case `storage_free_bytes` is 0. Cheap: no allocations, no model access. */
FASTEL_API int fastel_device_info(const char *storage_path, fastel_device *out);

/* Free bytes on the volume that contains `path`. */
FASTEL_API int fastel_storage_free(const char *path, size_t *out_bytes);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* FASTEL_H */
