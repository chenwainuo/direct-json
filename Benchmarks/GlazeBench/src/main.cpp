#include <glaze/glaze.hpp>

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <optional>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#if defined(__APPLE__)
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
extern char** environ;
#endif

// MARK: - Owned Models (1:1 parity with BenchFixtures/ModelsAndPayloads.swift)

struct UserProfile {
    int64_t id{};
    std::string username{};
    std::string displayName{};
    std::optional<std::string> email{};
    int64_t followers{};
    int64_t following{};
    double score{};
    bool isVerified{};
};

struct SharedPrefixMetrics {
    int64_t user_profile_id{};
    int64_t user_profile_lv{};
    int64_t user_profile_xp{};
    int64_t user_created_at{};
    int64_t user_updated_at{};
    int64_t user_deleted_at{};
    std::string user_session_id{};
    std::string user_country_cd{};
    double metric_value_p50{};
    double metric_value_p90{};
    double metric_value_p95{};
    double metric_value_p99{};
    int64_t metric_count_ok{};
    int64_t metric_count_er{};
    int64_t metric_count_to{};
    int64_t metric_count_rt{};
};

struct OrderItem {
    std::string sku{};
    std::string name{};
    int64_t quantity{};
    double unitPrice{};
    std::optional<double> discount{};
};

struct OrderRecord {
    int64_t order_id{};
    std::string status{};
    double totalAmount{};
    std::string currency{};
    bool express{};
    std::vector<OrderItem> items{};
    std::optional<std::string> note{};
};

struct FeedResponse {
    std::string requestId{};
    int64_t timestamp{};
    int64_t totalCount{};
    bool hasMore{};
    std::vector<OrderRecord> orders{};
};

struct SparseItem {
    int64_t id{};
    std::string name{};
    double price{};
    bool inStock{};
};

// MARK: - Zero-Copy Models (std::string_view backed)

struct OrderItemZC {
    std::string_view sku{};
    std::string_view name{};
    int64_t quantity{};
    double unitPrice{};
    std::optional<double> discount{};
};

struct OrderRecordZC {
    int64_t order_id{};
    std::string_view status{};
    double totalAmount{};
    std::string_view currency{};
    bool express{};
    std::vector<OrderItemZC> items{};
    std::optional<std::string_view> note{};
};

struct FeedResponseZC {
    std::string_view requestId{};
    int64_t timestamp{};
    int64_t totalCount{};
    bool hasMore{};
    std::vector<OrderRecordZC> orders{};
};

struct SparseItemZC {
    int64_t id{};
    std::string_view name{};
    double price{};
    bool inStock{};
};

// MARK: - Checksums (1:1 parity with SwiftBench and SonicRSBench)

inline int64_t checksum(const UserProfile& u) noexcept {
    return u.id + u.followers + static_cast<int64_t>(u.username.size());
}

inline int64_t checksum(const SharedPrefixMetrics& m) noexcept {
    return m.user_profile_id + m.metric_count_ok + static_cast<int64_t>(m.user_session_id.size());
}

inline int64_t checksum(const FeedResponse& f) noexcept {
    return static_cast<int64_t>(f.orders.size()) + f.totalCount + static_cast<int64_t>(f.requestId.size());
}

inline int64_t checksum(const FeedResponseZC& f) noexcept {
    return static_cast<int64_t>(f.orders.size()) + f.totalCount + static_cast<int64_t>(f.requestId.size());
}

inline int64_t checksum(const std::vector<OrderItem>& items) noexcept {
    if (items.empty()) return 0;
    return static_cast<int64_t>(items.size()) + items.front().quantity +
           static_cast<int64_t>(items.back().sku.size());
}

inline int64_t checksum(const std::vector<OrderItemZC>& items) noexcept {
    if (items.empty()) return 0;
    return static_cast<int64_t>(items.size()) + items.front().quantity +
           static_cast<int64_t>(items.back().sku.size());
}

inline int64_t checksum(const std::vector<SparseItem>& items) noexcept {
    if (items.empty()) return 0;
    return static_cast<int64_t>(items.size()) + items.front().id;
}

inline int64_t checksum(const std::vector<SparseItemZC>& items) noexcept {
    if (items.empty()) return 0;
    return static_cast<int64_t>(items.size()) + items.front().id;
}

// MARK: - Glaze Compile-Time Options

struct SparseStrictSkipOpts : glz::opts {
    bool validate_skipped = true;
};

struct ShrinkOpts : glz::opts {
    bool shrink_to_fit = true;
};

consteval auto make_sparse_strict_opts() {
    SparseStrictSkipOpts o{};
    o.error_on_unknown_keys = false;
    o.validate_skipped = true;
    return o;
}

consteval auto make_shrink_opts(bool error_on_unknown) {
    ShrinkOpts o{};
    o.error_on_unknown_keys = error_on_unknown;
    o.shrink_to_fit = true;
    return o;
}

inline constexpr glz::opts kDefaultOpts{};
inline constexpr auto kPaddedOpts = glz::is_padded_on<kDefaultOpts>();
inline constexpr glz::opts kSparseFastSkipOpts{.error_on_unknown_keys = false};
inline constexpr auto kSparseFastSkipPaddedOpts = glz::is_padded_on<kSparseFastSkipOpts>();
inline constexpr auto kSparseStrictOpts = make_sparse_strict_opts();
inline constexpr auto kSparseStrictPaddedOpts = glz::is_padded_on<kSparseStrictOpts>();
inline constexpr glz::opts kWriteDefaultOpts{}; // skip_null_members = true
inline constexpr glz::opts kWriteNullsOpts{.skip_null_members = false};
inline constexpr auto kShrinkDefaultOpts = make_shrink_opts(true);
inline constexpr auto kShrinkSparseOpts = make_shrink_opts(false);

// MARK: - Helpers

template <class T>
inline void do_not_optimize(T const& value) noexcept {
    asm volatile("" : : "r,m"(value) : "memory");
}

template <class T>
inline void do_not_optimize(T& value) noexcept {
    asm volatile("" : "+r,m"(value) : : "memory");
}

struct PaddedBuffer {
    std::string storage;
    size_t len = 0;

    static PaddedBuffer from_string(const std::string& src) {
        PaddedBuffer pb;
        pb.len = src.size();
        pb.storage.reserve(src.size() + glz::padding_bytes);
        pb.storage.assign(src.data(), src.size());
        pb.storage.append(glz::padding_bytes, '\0');
        return pb;
    }

    std::string_view view() const noexcept { return {storage.data(), len}; }
};

static std::string read_file(const std::string& path) {
    std::ifstream ifs(path, std::ios::binary | std::ios::ate);
    if (!ifs) {
        std::cerr << "Failed to open fixture: " << path << "\n"
                  << "Hint: run `swift run --package-path Benchmarks/SwiftBench -c release "
                     "DirectJSONBenchmark --dump-fixtures Benchmarks/fixtures` first.\n";
        std::exit(1);
    }
    const auto sz = ifs.tellg();
    ifs.seekg(0, std::ios::beg);
    std::string out(static_cast<size_t>(sz), '\0');
    if (sz > 0 && !ifs.read(out.data(), sz)) {
        std::cerr << "Failed to read fixture: " << path << "\n";
        std::exit(1);
    }
    return out;
}

static std::string format_bytes(int64_t bytes) {
    std::ostringstream oss;
    oss << std::fixed;
    if (bytes < 1024) {
        oss << bytes << "B";
    } else if (bytes < 1024 * 1024) {
        oss << std::setprecision(1) << (static_cast<double>(bytes) / 1024.0) << "KB";
    } else {
        oss << std::setprecision(2) << (static_cast<double>(bytes) / (1024.0 * 1024.0)) << "MB";
    }
    return oss.str();
}

static std::string format_speed(size_t bytes_len, size_t iters, double ms) {
    const double total_mb = static_cast<double>(bytes_len * iters) / (1024.0 * 1024.0);
    const double mbs = total_mb / (ms / 1000.0);
    std::ostringstream oss;
    oss << std::fixed << std::setprecision(2) << std::setw(7) << ms << "ms ("
        << std::setprecision(0) << std::setw(5) << mbs << " MB/s)";
    return oss.str();
}

template <auto DefaultOpts, auto PaddedOpts, class T>
static void bench_decode_pair(const char* name, const std::string& raw, size_t iters) {
    const PaddedBuffer padded = PaddedBuffer::from_string(raw);
    const size_t warmup = std::clamp<size_t>(iters / 20, 3, 50);

    // Parity verification
    T v_def{};
    if (auto ec = glz::read<DefaultOpts>(v_def, raw); ec) {
        std::cerr << "Glaze default decode failed on " << name << ": "
                  << glz::format_error(ec, raw) << "\n";
        std::exit(1);
    }
    T v_pad{};
    if (auto ec = glz::read<PaddedOpts>(v_pad, padded.view()); ec) {
        std::cerr << "Glaze padded decode failed on " << name << ": "
                  << glz::format_error(ec, padded.view()) << "\n";
        std::exit(1);
    }
    const int64_t expected_sum = checksum(v_def);
    if (checksum(v_pad) != expected_sum) {
        std::cerr << "Checksum mismatch (default vs padded) on " << name << "\n";
        std::exit(1);
    }

    // Warmup
    for (size_t i = 0; i < warmup; ++i) {
        T a{};
        auto ec1 = glz::read<DefaultOpts>(a, raw);
        do_not_optimize(ec1);
        auto c1 = checksum(a);
        do_not_optimize(c1);

        T b{};
        auto ec2 = glz::read<PaddedOpts>(b, padded.view());
        do_not_optimize(ec2);
        auto c2 = checksum(b);
        do_not_optimize(c2);
    }

    using clock = std::chrono::steady_clock;

    // Default (unpadded, null-terminated std::string)
    int64_t sink_def = 0;
    const auto t0 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        T obj{};
        std::string_view input{raw};
        do_not_optimize(input);
        auto ec = glz::read<DefaultOpts>(obj, input);
        if (ec) [[unlikely]] std::abort();
        sink_def += checksum(obj);
    }
    const double ms_def =
        std::chrono::duration<double, std::milli>(clock::now() - t0).count();
    do_not_optimize(sink_def);

    // Padded (16B trailing slack)
    int64_t sink_pad = 0;
    const auto t1 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        T obj{};
        std::string_view input = padded.view();
        do_not_optimize(input);
        auto ec = glz::read<PaddedOpts>(obj, input);
        if (ec) [[unlikely]] std::abort();
        sink_pad += checksum(obj);
    }
    const double ms_pad =
        std::chrono::duration<double, std::milli>(clock::now() - t1).count();
    do_not_optimize(sink_pad);

    if (sink_def != sink_pad) {
        std::cerr << "Sink mismatch on " << name << "\n";
        std::exit(1);
    }

    const double size_kb = static_cast<double>(raw.size()) / 1024.0;
    std::cout << std::left << std::setw(34) << name << " | " << std::right << std::fixed
              << std::setprecision(2) << std::setw(6) << size_kb << " KB | " << std::setw(7)
              << iters << " | " << format_speed(raw.size(), iters, ms_def) << " | "
              << format_speed(raw.size(), iters, ms_pad) << "\n";
}

template <auto DefaultOpts, auto PaddedOpts, class T>
static void bench_decode_reused(const char* name, const std::string& raw, size_t iters) {
    const PaddedBuffer padded = PaddedBuffer::from_string(raw);
    const size_t warmup = std::clamp<size_t>(iters / 20, 3, 50);

    T obj_def{};
    T obj_pad{};
    for (size_t i = 0; i < warmup; ++i) {
        if (glz::read<DefaultOpts>(obj_def, raw)) std::abort();
        if (glz::read<PaddedOpts>(obj_pad, padded.view())) std::abort();
    }

    using clock = std::chrono::steady_clock;

    int64_t sink_def = 0;
    const auto t0 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        std::string_view input{raw};
        do_not_optimize(input);
        if (glz::read<DefaultOpts>(obj_def, input)) [[unlikely]] std::abort();
        sink_def += checksum(obj_def);
    }
    const double ms_def =
        std::chrono::duration<double, std::milli>(clock::now() - t0).count();
    do_not_optimize(sink_def);

    int64_t sink_pad = 0;
    const auto t1 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        std::string_view input = padded.view();
        do_not_optimize(input);
        if (glz::read<PaddedOpts>(obj_pad, input)) [[unlikely]] std::abort();
        sink_pad += checksum(obj_pad);
    }
    const double ms_pad =
        std::chrono::duration<double, std::milli>(clock::now() - t1).count();
    do_not_optimize(sink_pad);

    if (sink_def != sink_pad) std::abort();

    const double size_kb = static_cast<double>(raw.size()) / 1024.0;
    std::cout << std::left << std::setw(34) << name << " | " << std::right << std::fixed
              << std::setprecision(2) << std::setw(6) << size_kb << " KB | " << std::setw(7)
              << iters << " | " << format_speed(raw.size(), iters, ms_def) << " | "
              << format_speed(raw.size(), iters, ms_pad) << "\n";
}

template <class T>
static void bench_encode_modes(const char* name, const T& value, size_t iters) {
    // Round-trip sanity check for both skip_null_members=true and false
    std::string sample_def;
    if (auto ec = glz::write<kWriteDefaultOpts>(value, sample_def); ec) {
        std::cerr << "Glaze encode (default) failed on " << name << "\n";
        std::exit(1);
    }
    std::string sample_nulls;
    if (auto ec = glz::write<kWriteNullsOpts>(value, sample_nulls); ec) {
        std::cerr << "Glaze encode (explicit null) failed on " << name << "\n";
        std::exit(1);
    }
    {
        T rt1{}, rt2{};
        if (glz::read<kDefaultOpts>(rt1, sample_def) || glz::read<kDefaultOpts>(rt2, sample_nulls)) {
            std::cerr << "Glaze encode round-trip decode failed on " << name << "\n";
            std::exit(1);
        }
        if (checksum(rt1) != checksum(value) || checksum(rt2) != checksum(value)) {
            std::cerr << "Glaze encode round-trip checksum mismatch on " << name << "\n";
            std::exit(1);
        }
    }

    const size_t warmup = std::clamp<size_t>(iters / 20, 3, 50);
    std::string reuse_def;
    std::string reuse_nulls;
    for (size_t i = 0; i < warmup; ++i) {
        std::string fresh1;
        (void)glz::write<kWriteDefaultOpts>(value, fresh1);
        do_not_optimize(fresh1);
        (void)glz::write<kWriteDefaultOpts>(value, reuse_def);
        do_not_optimize(reuse_def);
        std::string fresh2;
        (void)glz::write<kWriteNullsOpts>(value, fresh2);
        do_not_optimize(fresh2);
        (void)glz::write<kWriteNullsOpts>(value, reuse_nulls);
        do_not_optimize(reuse_nulls);
    }

    using clock = std::chrono::steady_clock;

    // 1. Fresh std::string (default: skip_null_members = true)
    size_t sink1 = 0;
    const auto t0 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        std::string out;
        if (glz::write<kWriteDefaultOpts>(value, out)) [[unlikely]] std::abort();
        sink1 += out.size();
        do_not_optimize(out);
    }
    const double ms_fresh_def =
        std::chrono::duration<double, std::milli>(clock::now() - t0).count();
    do_not_optimize(sink1);

    // 2. Reused std::string (default: skip_null_members = true)
    size_t sink2 = 0;
    const auto t1 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        if (glz::write<kWriteDefaultOpts>(value, reuse_def)) [[unlikely]] std::abort();
        sink2 += reuse_def.size();
        do_not_optimize(reuse_def);
    }
    const double ms_reuse_def =
        std::chrono::duration<double, std::milli>(clock::now() - t1).count();
    do_not_optimize(sink2);

    // 3. Fresh std::string (explicit null: skip_null_members = false)
    size_t sink3 = 0;
    const auto t2 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        std::string out;
        if (glz::write<kWriteNullsOpts>(value, out)) [[unlikely]] std::abort();
        sink3 += out.size();
        do_not_optimize(out);
    }
    const double ms_fresh_nulls =
        std::chrono::duration<double, std::milli>(clock::now() - t2).count();
    do_not_optimize(sink3);

    // 4. Reused std::string (explicit null: skip_null_members = false)
    size_t sink4 = 0;
    const auto t3 = clock::now();
    for (size_t i = 0; i < iters; ++i) {
        if (glz::write<kWriteNullsOpts>(value, reuse_nulls)) [[unlikely]] std::abort();
        sink4 += reuse_nulls.size();
        do_not_optimize(reuse_nulls);
    }
    const double ms_reuse_nulls =
        std::chrono::duration<double, std::milli>(clock::now() - t3).count();
    do_not_optimize(sink4);

    if (sink1 != sink2 || sink3 != sink4) std::abort();

    const double size_kb = static_cast<double>(sample_nulls.size()) / 1024.0;
    std::cout << std::left << std::setw(26) << name << " | " << std::right << std::fixed
              << std::setprecision(2) << std::setw(6) << size_kb << " KB | " << std::setw(7)
              << iters << " | " << format_speed(sample_def.size(), iters, ms_fresh_def) << " | "
              << format_speed(sample_def.size(), iters, ms_reuse_def) << " | "
              << format_speed(sample_nulls.size(), iters, ms_fresh_nulls) << " | "
              << format_speed(sample_nulls.size(), iters, ms_reuse_nulls) << "\n";
}

// MARK: - Isolated Subprocess Memory Benchmark (Darwin TASK_VM_INFO + malloc_zone_statistics)

#if defined(__APPLE__)
struct VMStats {
    uint64_t phys = 0;
    uint64_t peak = 0;
};

struct MallocStats {
    int64_t size_in_use = 0;
    int64_t blocks_in_use = 0;
};

static VMStats current_vm_stats() {
    task_vm_info_data_t info{};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    const kern_return_t kr =
        task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&info), &count);
    if (kr != KERN_SUCCESS) {
        std::cerr << "task_info(TASK_VM_INFO) failed: " << kr << "\n";
        std::exit(1);
    }
    const uint64_t peak =
        info.ledger_phys_footprint_peak > 0 ? static_cast<uint64_t>(info.ledger_phys_footprint_peak) : 0;
    return {info.phys_footprint, peak};
}

static MallocStats current_malloc_stats() {
    malloc_statistics_t stats{};
    malloc_zone_statistics(nullptr, &stats);
    return {static_cast<int64_t>(stats.size_in_use), static_cast<int64_t>(stats.blocks_in_use)};
}

static void run_memory_probe(const std::string& workload, const std::string& engine,
                             const std::string& fixture_path) {
    const std::string raw = read_file(fixture_path);

    VMStats before_vm{}, after_vm{};
    MallocStats before_m{}, after_m{};
    int64_t sink = 0;

    if (workload == "decode-large") {
        const std::string warm =
            R"([{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}])";
        if (engine == "glaze-owned") {
            {
                std::vector<OrderItem> w;
                if (glz::read<kDefaultOpts>(w, warm)) std::abort();
                do_not_optimize(w);
            }
            before_vm = current_vm_stats();
            before_m = current_malloc_stats();
            std::vector<OrderItem> decoded;
            if (glz::read<kDefaultOpts>(decoded, raw)) std::abort();
            do_not_optimize(decoded);
            after_vm = current_vm_stats();
            after_m = current_malloc_stats();
            sink = checksum(decoded);
        } else if (engine == "glaze-owned-shrink") {
            {
                std::vector<OrderItem> w;
                if (glz::read<kShrinkDefaultOpts>(w, warm)) std::abort();
                do_not_optimize(w);
            }
            before_vm = current_vm_stats();
            before_m = current_malloc_stats();
            std::vector<OrderItem> decoded;
            if (glz::read<kShrinkDefaultOpts>(decoded, raw)) std::abort();
            do_not_optimize(decoded);
            after_vm = current_vm_stats();
            after_m = current_malloc_stats();
            sink = checksum(decoded);
        } else if (engine == "glaze-zc") {
            {
                std::vector<OrderItemZC> w;
                if (glz::read<kDefaultOpts>(w, warm)) std::abort();
                do_not_optimize(w);
            }
            before_vm = current_vm_stats();
            before_m = current_malloc_stats();
            std::vector<OrderItemZC> decoded;
            if (glz::read<kDefaultOpts>(decoded, raw)) std::abort();
            do_not_optimize(decoded);
            after_vm = current_vm_stats();
            after_m = current_malloc_stats();
            sink = checksum(decoded);
        } else {
            std::cerr << "Unknown engine: " << engine << "\n";
            std::exit(1);
        }
    } else if (workload == "decode-sparse") {
        const std::string warm = R"([{"id":1,"name":"W","price":1.0,"inStock":true}])";
        if (engine == "glaze-owned") {
            {
                std::vector<SparseItem> w;
                if (glz::read<kSparseFastSkipOpts>(w, warm)) std::abort();
                do_not_optimize(w);
            }
            before_vm = current_vm_stats();
            before_m = current_malloc_stats();
            std::vector<SparseItem> decoded;
            if (glz::read<kSparseFastSkipOpts>(decoded, raw)) std::abort();
            do_not_optimize(decoded);
            after_vm = current_vm_stats();
            after_m = current_malloc_stats();
            sink = checksum(decoded);
        } else if (engine == "glaze-owned-shrink") {
            {
                std::vector<SparseItem> w;
                if (glz::read<kShrinkSparseOpts>(w, warm)) std::abort();
                do_not_optimize(w);
            }
            before_vm = current_vm_stats();
            before_m = current_malloc_stats();
            std::vector<SparseItem> decoded;
            if (glz::read<kShrinkSparseOpts>(decoded, raw)) std::abort();
            do_not_optimize(decoded);
            after_vm = current_vm_stats();
            after_m = current_malloc_stats();
            sink = checksum(decoded);
        } else if (engine == "glaze-zc") {
            {
                std::vector<SparseItemZC> w;
                if (glz::read<kSparseFastSkipOpts>(w, warm)) std::abort();
                do_not_optimize(w);
            }
            before_vm = current_vm_stats();
            before_m = current_malloc_stats();
            std::vector<SparseItemZC> decoded;
            if (glz::read<kSparseFastSkipOpts>(decoded, raw)) std::abort();
            do_not_optimize(decoded);
            after_vm = current_vm_stats();
            after_m = current_malloc_stats();
            sink = checksum(decoded);
        } else {
            std::cerr << "Unknown engine: " << engine << "\n";
            std::exit(1);
        }
    } else if (workload == "encode-large") {
        std::vector<OrderItem> items;
        if (glz::read<kDefaultOpts>(items, raw)) std::abort();
        // Warmup on single element
        {
            std::vector<OrderItem> one{items.front()};
            std::string w;
            if (glz::write<kWriteDefaultOpts>(one, w)) std::abort();
            do_not_optimize(w);
        }
        before_vm = current_vm_stats();
        before_m = current_malloc_stats();
        std::string out;
        if (engine == "glaze-default") {
            if (glz::write<kWriteDefaultOpts>(items, out)) std::abort();
        } else if (engine == "glaze-nulls") {
            if (glz::write<kWriteNullsOpts>(items, out)) std::abort();
        } else {
            std::cerr << "Unknown engine: " << engine << "\n";
            std::exit(1);
        }
        do_not_optimize(out);
        after_vm = current_vm_stats();
        after_m = current_malloc_stats();
        sink = static_cast<int64_t>(out.size());
    } else {
        std::cerr << "Unknown workload: " << workload << "\n";
        std::exit(1);
    }

    const int64_t peak_delta =
        after_vm.peak > before_vm.peak ? static_cast<int64_t>(after_vm.peak - before_vm.peak) : 0;
    const int64_t retained_phys =
        after_vm.phys > before_vm.phys ? static_cast<int64_t>(after_vm.phys - before_vm.phys) : 0;
    const int64_t retained_malloc = std::max<int64_t>(0, after_m.size_in_use - before_m.size_in_use);
    const int64_t blocks_delta = std::max<int64_t>(0, after_m.blocks_in_use - before_m.blocks_in_use);

    std::cout << peak_delta << " " << retained_phys << " " << retained_malloc << " "
              << blocks_delta << " " << sink << "\n";
}

struct MemSample {
    int64_t peak_delta = 0;
    int64_t retained_phys = 0;
    int64_t retained_malloc = 0;
    int64_t blocks_delta = 0;
    int64_t sink = 0;
};

static MemSample run_subprocess_probe(const std::string& binary, const std::string& workload,
                                      const std::string& engine, const std::string& fixture_path) {
    std::array<MemSample, 3> samples{};
    for (int run = 0; run < 3; ++run) {
        int pipefd[2];
        if (pipe(pipefd) != 0) std::abort();

        posix_spawn_file_actions_t actions;
        posix_spawn_file_actions_init(&actions);
        posix_spawn_file_actions_addclose(&actions, pipefd[0]);
        posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
        posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDERR_FILENO);
        posix_spawn_file_actions_addclose(&actions, pipefd[1]);

        std::string flag = "--mem-probe";
        char* argv[] = {
            const_cast<char*>(binary.c_str()),
            const_cast<char*>(flag.c_str()),
            const_cast<char*>(workload.c_str()),
            const_cast<char*>(engine.c_str()),
            const_cast<char*>(fixture_path.c_str()),
            nullptr,
        };

        pid_t pid = 0;
        const int rc = posix_spawn(&pid, binary.c_str(), &actions, nullptr, argv, environ);
        posix_spawn_file_actions_destroy(&actions);
        close(pipefd[1]);
        if (rc != 0) {
            std::cerr << "posix_spawn failed: " << std::strerror(rc) << "\n";
            std::exit(1);
        }

        std::string output;
        char buf[256];
        ssize_t n = 0;
        while ((n = read(pipefd[0], buf, sizeof(buf))) > 0) {
            output.append(buf, static_cast<size_t>(n));
        }
        close(pipefd[0]);

        int status = 0;
        waitpid(pid, &status, 0);
        if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
            std::cerr << "mem-probe failed (" << workload << "/" << engine << "): " << output
                      << "\n";
            std::exit(1);
        }

        std::istringstream iss(output);
        MemSample s{};
        if (!(iss >> s.peak_delta >> s.retained_phys >> s.retained_malloc >> s.blocks_delta >>
              s.sink)) {
            std::cerr << "Malformed mem-probe output (" << workload << "/" << engine
                      << "): " << output << "\n";
            std::exit(1);
        }
        samples[static_cast<size_t>(run)] = s;
    }

    auto median_of = [&](auto proj) {
        std::array<int64_t, 3> vals{proj(samples[0]), proj(samples[1]), proj(samples[2])};
        std::sort(vals.begin(), vals.end());
        return vals[1];
    };

    return {
        median_of([](const MemSample& s) { return s.peak_delta; }),
        median_of([](const MemSample& s) { return s.retained_phys; }),
        median_of([](const MemSample& s) { return s.retained_malloc; }),
        median_of([](const MemSample& s) { return s.blocks_delta; }),
        samples[0].sink,
    };
}

static void run_memory_benchmark_suite(const std::string& binary, const std::string& dir) {
    const std::string large_path = dir + "/large_array_50k.json";
    const std::string sparse_path = dir + "/sparse_15k.json";
    const int64_t large_size = static_cast<int64_t>(read_file(large_path).size());
    const int64_t sparse_size = static_cast<int64_t>(read_file(sparse_path).size());

    auto print_section = [&](const char* title, const std::string& workload, int64_t size_bytes,
                             const std::string& path,
                             const std::vector<std::pair<const char*, const char*>>& rows) {
        std::cout << "\n"
                  << title << " (JSON Size: " << format_bytes(size_bytes)
                  << ", Median of 3 Isolated Processes)\n";
        std::cout << std::string(112, '-') << "\n";
        std::cout << std::left << std::setw(36) << "Engine" << " | " << std::setw(17)
                  << "Peak Phys Delta" << " | " << std::setw(16) << "Retained Phys" << " | "
                  << std::setw(17) << "Retained Malloc" << " | " << std::setw(14) << "Live Blocks"
                  << "\n";
        std::cout << std::string(112, '-') << "\n";

        std::optional<int64_t> baseline_sink;
        for (const auto& [label, engine] : rows) {
            const MemSample s = run_subprocess_probe(binary, workload, engine, path);
            if (baseline_sink && workload != "encode-large" && s.sink != *baseline_sink) {
                std::cerr << "Checksum mismatch on " << workload << "/" << engine << ": " << s.sink
                          << " != " << *baseline_sink << "\n";
                std::exit(1);
            }
            if (!baseline_sink) baseline_sink = s.sink;

            std::cout << std::left << std::setw(36) << label << " | " << std::setw(17)
                      << format_bytes(s.peak_delta) << " | " << std::setw(16)
                      << format_bytes(s.retained_phys) << " | " << std::setw(17)
                      << format_bytes(s.retained_malloc) << " | " << std::setw(14)
                      << s.blocks_delta << "\n";
        }
        std::cout << std::string(112, '-') << "\n";
    };

    const std::vector<std::pair<const char*, const char*>> decode_engines = {
        {"glaze (Owned, default)", "glaze-owned"},
        {"glaze (Owned, shrink_to_fit)", "glaze-owned-shrink"},
        {"glaze (ZeroCopy, string_view)", "glaze-zc"},
    };

    print_section("Decode Memory: Large Array (50k items)", "decode-large", large_size, large_path,
                  decode_engines);
    print_section("Decode Memory: Sparse Projection (15k items)", "decode-sparse", sparse_size,
                  sparse_path, decode_engines);
    print_section("Encode Memory: Large Array (50k items -> std::string)", "encode-large",
                  large_size, large_path,
                  {
                      {"glaze (write_json, default)", "glaze-default"},
                      {"glaze (write_json, explicit null)", "glaze-nulls"},
                  });
}
#endif

// MARK: - Main

int main(int argc, char** argv) {
#if defined(__APPLE__)
    for (int i = 1; i < argc; ++i) {
        if (std::string_view(argv[i]) == "--mem-probe" && i + 3 < argc) {
            run_memory_probe(argv[i + 1], argv[i + 2], argv[i + 3]);
            return 0;
        }
    }
    for (int i = 1; i < argc; ++i) {
        if (std::string_view(argv[i]) == "--memory") {
            const std::string dir = (i + 1 < argc) ? argv[i + 1] : "../fixtures";
            run_memory_benchmark_suite(argv[0], dir);
            return 0;
        }
    }
#endif

    const std::string dir = (argc > 1) ? argv[1] : "../fixtures";

    const std::string small = read_file(dir + "/small.json");
    const std::string shared = read_file(dir + "/shared_prefix.json");
    const std::string medium = read_file(dir + "/medium_feed.json");
    const std::string pretty = read_file(dir + "/pretty_medium_feed.json");
    const std::string reversed = read_file(dir + "/reversed_medium_feed.json");
    const std::string large = read_file(dir + "/large_array.json");
    const std::string sparse = read_file(dir + "/sparse.json");

    // Warm up Apple Silicon P-core frequency before timing microbenchmarks
    {
        using clock = std::chrono::steady_clock;
        const auto start = clock::now();
        int64_t warm_sink = 0;
        while (std::chrono::duration<double, std::milli>(clock::now() - start).count() < 150.0) {
            UserProfile tmp{};
            if (glz::read<kDefaultOpts>(tmp, small)) std::abort();
            warm_sink += checksum(tmp);
        }
        do_not_optimize(warm_sink);
    }

    std::string simd_json;
    (void)glz::write_json(glz::simd_info, simd_json);

    std::cout << "glaze " << int(glz::version.major) << "." << int(glz::version.minor) << "."
              << int(glz::version.patch) << " Release Benchmark (C++23, -O3 -mcpu=native -DNDEBUG)\n";
    std::cout << "SIMD backends: " << simd_json << "\n";
    std::cout << std::string(108, '-') << "\n";
    std::cout << std::left << std::setw(34) << "Decode (Fresh Target / Iter)" << " | "
              << std::right << std::setw(9) << "Size" << " | " << std::setw(7) << "Iters"
              << " | " << std::left << std::setw(21) << "glaze (Default)" << " | "
              << std::setw(21) << "glaze (Padded 16B)" << "\n";
    std::cout << std::string(108, '-') << "\n";

    bench_decode_pair<kDefaultOpts, kPaddedOpts, UserProfile>(
        "Small Struct (owned)", small, 100'000);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, SharedPrefixMetrics>(
        "Shared-Prefix (16 keys)", shared, 50'000);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, FeedResponse>(
        "Medium Feed (owned)", medium, 3'000);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, FeedResponseZC>(
        "Medium Feed (ZeroCopy)", medium, 3'000);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, FeedResponse>(
        "Pretty Feed (owned)", pretty, 1'500);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, FeedResponse>(
        "Out-of-Order Feed (owned)", reversed, 3'000);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, std::vector<OrderItem>>(
        "Large Array (5k owned)", large, 150);
    bench_decode_pair<kDefaultOpts, kPaddedOpts, std::vector<OrderItemZC>>(
        "Large Array (5k ZeroCopy)", large, 150);
    bench_decode_pair<kSparseFastSkipOpts, kSparseFastSkipPaddedOpts, std::vector<SparseItem>>(
        "Sparse Proj (1.5k owned, fastSkip)", sparse, 150);
    bench_decode_pair<kSparseStrictOpts, kSparseStrictPaddedOpts, std::vector<SparseItem>>(
        "Sparse Proj (1.5k owned, strict)", sparse, 150);
    bench_decode_pair<kSparseFastSkipOpts, kSparseFastSkipPaddedOpts, std::vector<SparseItemZC>>(
        "Sparse Proj (1.5k ZC, fastSkip)", sparse, 150);
    bench_decode_pair<kSparseStrictOpts, kSparseStrictPaddedOpts, std::vector<SparseItemZC>>(
        "Sparse Proj (1.5k ZC, strict)", sparse, 150);
    std::cout << std::string(108, '-') << "\n";

    std::cout << "\nDecode (Reused Target Object Across Iterations - C++ In-Place Reuse)\n";
    std::cout << std::string(108, '-') << "\n";
    std::cout << std::left << std::setw(34) << "Benchmark" << " | "
              << std::right << std::setw(9) << "Size" << " | " << std::setw(7) << "Iters"
              << " | " << std::left << std::setw(21) << "glaze (Default)" << " | "
              << std::setw(21) << "glaze (Padded 16B)" << "\n";
    std::cout << std::string(108, '-') << "\n";

    bench_decode_reused<kDefaultOpts, kPaddedOpts, FeedResponse>(
        "Medium Feed (owned, reused)", medium, 3'000);
    bench_decode_reused<kDefaultOpts, kPaddedOpts, FeedResponseZC>(
        "Medium Feed (ZC, reused)", medium, 3'000);
    bench_decode_reused<kDefaultOpts, kPaddedOpts, std::vector<OrderItem>>(
        "Large Array (5k owned, reused)", large, 150);
    bench_decode_reused<kDefaultOpts, kPaddedOpts, std::vector<OrderItemZC>>(
        "Large Array (5k ZC, reused)", large, 150);
    bench_decode_reused<kSparseFastSkipOpts, kSparseFastSkipPaddedOpts, std::vector<SparseItem>>(
        "Sparse Proj (1.5k owned, reused)", sparse, 150);
    bench_decode_reused<kSparseFastSkipOpts, kSparseFastSkipPaddedOpts, std::vector<SparseItemZC>>(
        "Sparse Proj (1.5k ZC, reused)", sparse, 150);
    std::cout << std::string(108, '-') << "\n";

    UserProfile u{};
    SharedPrefixMetrics m{};
    FeedResponse f{};
    std::vector<OrderItem> items{};
    if (glz::read<kDefaultOpts>(u, small) || glz::read<kDefaultOpts>(m, shared) ||
        glz::read<kDefaultOpts>(f, medium) || glz::read<kDefaultOpts>(items, large)) {
        std::cerr << "Failed to prepare encode inputs\n";
        return 1;
    }

    std::cout << "\nglaze Encode Benchmark (Fresh std::string vs Reused std::string)\n";
    std::cout << std::string(142, '-') << "\n";
    std::cout << std::left << std::setw(26) << "Benchmark" << " | "
              << std::right << std::setw(9) << "Size" << " | " << std::setw(7) << "Iters"
              << " | " << std::left << std::setw(21) << "Fresh (skip_null)" << " | "
              << std::setw(21) << "Reused (skip_null)" << " | "
              << std::setw(21) << "Fresh (nulls)" << " | "
              << std::setw(21) << "Reused (nulls)" << "\n";
    std::cout << std::string(142, '-') << "\n";

    bench_encode_modes("Encode Small Struct", u, 100'000);
    bench_encode_modes("Encode Shared-Prefix (16)", m, 50'000);
    bench_encode_modes("Encode Medium Feed", f, 3'000);
    bench_encode_modes("Encode Large Array (5k)", items, 150);
    std::cout << std::string(142, '-') << "\n";

    return 0;
}
