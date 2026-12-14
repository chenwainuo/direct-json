#include "CDirectJSONSIMD.h"

#if defined(__x86_64__) || defined(_M_X64)
#include <immintrin.h>

static int dj_cpu_tier = 0; // 0 = uninit, 1 = SSE2, 2 = AVX2+PCLMUL, 3 = AVX512BW+PCLMUL

__attribute__((constructor))
static void dj_init_cpu_tier(void) {
#if defined(__GNUC__) || defined(__clang__)
    __builtin_cpu_init();
    if (__builtin_cpu_supports("avx512f") && __builtin_cpu_supports("avx512bw")
        && __builtin_cpu_supports("avx512vl") && __builtin_cpu_supports("pclmul")) {
        dj_cpu_tier = 3;
    } else if (__builtin_cpu_supports("avx2") && __builtin_cpu_supports("pclmul")) {
        dj_cpu_tier = 2;
    } else {
        dj_cpu_tier = 1;
    }
#else
    dj_cpu_tier = 1;
#endif
}

static __attribute__((always_inline)) inline uint64_t dj_compute_valid_quotes(
    uint64_t quote_mask,
    uint64_t bs_mask,
    int *prev_escaped
) {
    if (__builtin_expect(bs_mask == 0, 1)) {
        if (__builtin_expect(*prev_escaped != 0, 0)) {
            *prev_escaped = 0;
            return quote_mask & ~1ULL;
        }
        return quote_mask;
    }
    uint64_t prev_esc_bit = (uint64_t)(*prev_escaped);
    uint64_t m = bs_mask & ~prev_esc_bit;
    uint64_t starts = m & ~(m << 1);
    const uint64_t even_mask = 0x5555555555555555ULL;
    const uint64_t odd_mask  = 0xAAAAAAAAAAAAAAAAULL;
    uint64_t even_follows = (m + (starts & even_mask)) ^ m;
    uint64_t odd_follows  = (m + (starts & odd_mask)) ^ m;
    uint64_t escaped = (even_follows & odd_mask) | (odd_follows & even_mask) | prev_esc_bit;
    *prev_escaped = (int)((m & ~escaped) >> 63);
    return quote_mask & ~escaped;
}

static __attribute__((always_inline)) inline uint64_t dj_prefix_xor_scalar(uint64_t x) {
    x ^= x << 1;
    x ^= x << 2;
    x ^= x << 4;
    x ^= x << 8;
    x ^= x << 16;
    x ^= x << 32;
    return x;
}

__attribute__((target("pclmul")))
static __attribute__((always_inline)) inline uint64_t dj_prefix_xor_pclmul(uint64_t x) {
    return (uint64_t)_mm_cvtsi128_si64(
        _mm_clmulepi64_si128(_mm_set_epi64x(0, (long long)x), _mm_set1_epi8((char)0xFF), 0)
    );
}

static inline const uint8_t *dj_skip_container_tail(
    const uint8_t *p,
    const uint8_t *end,
    int32_t local_depth,
    int32_t max_local_depth,
    int prev_in_string,
    int prev_escaped,
    int32_t *out_err,
    const uint8_t **out_err_ptr
) {
    while (p < end) {
        uint8_t b = *p;
        if (prev_in_string) {
            if (prev_escaped) {
                prev_escaped = 0;
            } else if (b == 0x5C) {
                prev_escaped = 1;
            } else if (b == 0x22) {
                prev_in_string = 0;
            }
        } else {
            if (b == 0x22) {
                prev_in_string = 1;
            } else if ((b | 0x20) == 0x7B) {
                local_depth += 1;
                if (local_depth > max_local_depth) {
                    *out_err = 2;
                    *out_err_ptr = p;
                    return NULL;
                }
            } else if ((b | 0x20) == 0x7D) {
                local_depth -= 1;
                if (local_depth == 0) {
                    *out_err = 0;
                    return p + 1;
                }
            }
        }
        p += 1;
    }
    *out_err = 1;
    *out_err_ptr = p;
    return NULL;
}

__attribute__((target("avx512f,avx512bw,avx512vl,pclmul,bmi,bmi2,popcnt")))
static const uint8_t *dj_skip_container_avx512(
    const uint8_t *p,
    const uint8_t *end,
    int32_t base_depth,
    int32_t max_depth,
    int32_t *out_err,
    const uint8_t **out_err_ptr
) {
    int32_t local_depth = 1;
    int32_t max_local = max_depth - base_depth;
    int prev_in_string = 0;
    int prev_escaped = 0;

    const __m512i cQuote = _mm512_set1_epi8(0x22);
    const __m512i cBS    = _mm512_set1_epi8(0x5C);
    const __m512i c20    = _mm512_set1_epi8(0x20);
    const __m512i cOpen  = _mm512_set1_epi8(0x7B);
    const __m512i cClose = _mm512_set1_epi8(0x7D);

    while (end - p >= 64) {
        __m512i v = _mm512_loadu_si512((const void *)p);
        uint64_t q_mask  = (uint64_t)_mm512_cmpeq_epi8_mask(v, cQuote);
        uint64_t bs_mask = (uint64_t)_mm512_cmpeq_epi8_mask(v, cBS);
        __m512i vo = _mm512_or_si512(v, c20);
        uint64_t raw_open  = (uint64_t)_mm512_cmpeq_epi8_mask(vo, cOpen);
        uint64_t raw_close = (uint64_t)_mm512_cmpeq_epi8_mask(vo, cClose);

        uint64_t valid_q = dj_compute_valid_quotes(q_mask, bs_mask, &prev_escaped);

        // Zero-PCLMUL fast path: no `{`, `[`, `}`, `]` anywhere in this 64B block!
        // Only quote parity is needed to carry `prev_in_string` into the next block.
        if (__builtin_expect((raw_open | raw_close) == 0, 1)) {
            prev_in_string ^= (__builtin_popcountll(valid_q) & 1);
            p += 64;
            continue;
        }

        uint64_t str_mask = dj_prefix_xor_pclmul(valid_q);
        if (prev_in_string) str_mask = ~str_mask;
        prev_in_string = (int)(str_mask >> 63);
        uint64_t non_str = ~str_mask;

        uint64_t open_mask  = raw_open & non_str;
        uint64_t close_mask = raw_close & non_str;

        uint64_t combined = open_mask | close_mask;
        if (combined == 0) {
            p += 64;
            continue;
        }
        if (open_mask == 0 && local_depth == 1) {
            *out_err = 0;
            return p + __builtin_ctzll(close_mask) + 1;
        }
        // Single balanced nested `{...}` or `[...]` inside this 64B block (`open < close`):
        if ((open_mask & (open_mask - 1)) == 0 && (close_mask & (close_mask - 1)) == 0
            && open_mask != 0 && open_mask < close_mask && local_depth < max_local) {
            p += 64;
            continue;
        }
        int32_t oc = __builtin_popcountll(open_mask);
        int32_t cc = __builtin_popcountll(close_mask);
        if (local_depth > cc && (local_depth + oc) <= max_local) {
            local_depth = local_depth + oc - cc;
            p += 64;
            continue;
        }
        while (combined != 0) {
            unsigned tz = (unsigned)__builtin_ctzll(combined);
            combined &= combined - 1;
            if ((open_mask >> tz) & 1ULL) {
                local_depth += 1;
                if (local_depth > max_local) {
                    *out_err = 2;
                    *out_err_ptr = p + tz;
                    return NULL;
                }
            } else {
                local_depth -= 1;
                if (local_depth == 0) {
                    *out_err = 0;
                    return p + tz + 1;
                }
            }
        }
        p += 64;
    }

    return dj_skip_container_tail(p, end, local_depth, max_local,
                                  prev_in_string, prev_escaped, out_err, out_err_ptr);
}

__attribute__((target("avx2,pclmul,bmi,bmi2,popcnt")))
static const uint8_t *dj_skip_container_avx2(
    const uint8_t *p,
    const uint8_t *end,
    int32_t base_depth,
    int32_t max_depth,
    int32_t *out_err,
    const uint8_t **out_err_ptr
) {
    int32_t local_depth = 1;
    int32_t max_local = max_depth - base_depth;
    int prev_in_string = 0;
    int prev_escaped = 0;

    const __m256i cQuote = _mm256_set1_epi8(0x22);
    const __m256i cBS    = _mm256_set1_epi8(0x5C);
    const __m256i c20    = _mm256_set1_epi8(0x20);
    const __m256i cOpen  = _mm256_set1_epi8(0x7B);
    const __m256i cClose = _mm256_set1_epi8(0x7D);

    while (end - p >= 64) {
        __m256i v0 = _mm256_loadu_si256((const __m256i *)(p + 0));
        __m256i v1 = _mm256_loadu_si256((const __m256i *)(p + 32));
        uint64_t q_mask = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v0, cQuote))
                        | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v1, cQuote)) << 32);
        uint64_t bs_mask = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v0, cBS))
                         | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v1, cBS)) << 32);
        __m256i o0 = _mm256_or_si256(v0, c20);
        __m256i o1 = _mm256_or_si256(v1, c20);
        uint64_t raw_open = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o0, cOpen))
                          | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o1, cOpen)) << 32);
        uint64_t raw_close = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o0, cClose))
                           | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o1, cClose)) << 32);

        uint64_t valid_q = dj_compute_valid_quotes(q_mask, bs_mask, &prev_escaped);

        if (__builtin_expect((raw_open | raw_close) == 0, 1)) {
            prev_in_string ^= (__builtin_popcountll(valid_q) & 1);
            p += 64;
            continue;
        }

        uint64_t str_mask = dj_prefix_xor_pclmul(valid_q);
        if (prev_in_string) str_mask = ~str_mask;
        prev_in_string = (int)(str_mask >> 63);
        uint64_t non_str = ~str_mask;

        uint64_t open_mask  = raw_open & non_str;
        uint64_t close_mask = raw_close & non_str;

        uint64_t combined = open_mask | close_mask;
        if (combined == 0) {
            p += 64;
            continue;
        }
        if (open_mask == 0 && local_depth == 1) {
            *out_err = 0;
            return p + __builtin_ctzll(close_mask) + 1;
        }
        if ((open_mask & (open_mask - 1)) == 0 && (close_mask & (close_mask - 1)) == 0
            && open_mask != 0 && open_mask < close_mask && local_depth < max_local) {
            p += 64;
            continue;
        }
        int32_t oc = __builtin_popcountll(open_mask);
        int32_t cc = __builtin_popcountll(close_mask);
        if (local_depth > cc && (local_depth + oc) <= max_local) {
            local_depth = local_depth + oc - cc;
            p += 64;
            continue;
        }
        while (combined != 0) {
            unsigned tz = (unsigned)__builtin_ctzll(combined);
            combined &= combined - 1;
            if ((open_mask >> tz) & 1ULL) {
                local_depth += 1;
                if (local_depth > max_local) {
                    *out_err = 2;
                    *out_err_ptr = p + tz;
                    return NULL;
                }
            } else {
                local_depth -= 1;
                if (local_depth == 0) {
                    *out_err = 0;
                    return p + tz + 1;
                }
            }
        }
        p += 64;
    }

    return dj_skip_container_tail(p, end, local_depth, max_local,
                                  prev_in_string, prev_escaped, out_err, out_err_ptr);
}

static const uint8_t *dj_skip_container_sse2(
    const uint8_t *p,
    const uint8_t *end,
    int32_t base_depth,
    int32_t max_depth,
    int32_t *out_err,
    const uint8_t **out_err_ptr
) {
    int32_t local_depth = 1;
    int32_t max_local = max_depth - base_depth;
    int prev_in_string = 0;
    int prev_escaped = 0;

    while (end - p >= 64) {
        dj_struct64_t s = dj_simd64_structural(p, 0);
        uint64_t valid_q = dj_compute_valid_quotes(s.quote, s.bs, &prev_escaped);
        if ((s.open | s.close) == 0) {
            prev_in_string ^= (__builtin_popcountll(valid_q) & 1);
            p += 64;
            continue;
        }
        uint64_t str_mask = dj_prefix_xor_scalar(valid_q);
        if (prev_in_string) str_mask = ~str_mask;
        prev_in_string = (int)(str_mask >> 63);
        uint64_t non_str = ~str_mask;
        uint64_t open_mask = s.open & non_str;
        uint64_t close_mask = s.close & non_str;
        uint64_t combined = open_mask | close_mask;
        if (combined == 0) {
            p += 64;
            continue;
        }
        if (open_mask == 0 && local_depth == 1) {
            *out_err = 0;
            return p + __builtin_ctzll(close_mask) + 1;
        }
        while (combined != 0) {
            unsigned tz = (unsigned)__builtin_ctzll(combined);
            combined &= combined - 1;
            if ((open_mask >> tz) & 1ULL) {
                local_depth += 1;
                if (local_depth > max_local) {
                    *out_err = 2;
                    *out_err_ptr = p + tz;
                    return NULL;
                }
            } else {
                local_depth -= 1;
                if (local_depth == 0) {
                    *out_err = 0;
                    return p + tz + 1;
                }
            }
        }
        p += 64;
    }

    return dj_skip_container_tail(p, end, local_depth, max_local,
                                  prev_in_string, prev_escaped, out_err, out_err_ptr);
}

const uint8_t *dj_skip_container_simd_fast(
    const uint8_t *p,
    const uint8_t *end,
    int32_t base_depth,
    int32_t max_depth,
    int32_t *out_err,
    const uint8_t **out_err_ptr
) {
    if (__builtin_expect(dj_cpu_tier == 3, 1)) {
        return dj_skip_container_avx512(p, end, base_depth, max_depth, out_err, out_err_ptr);
    }
    if (dj_cpu_tier == 2) {
        return dj_skip_container_avx2(p, end, base_depth, max_depth, out_err, out_err_ptr);
    }
    return dj_skip_container_sse2(p, end, base_depth, max_depth, out_err, out_err_ptr);
}

// 64B-per-iteration AVX-512BW + VPCLMULQDQ streaming unknown-field skipper (`fastSkipUnknownValues: true`):
// Precondition: `p` points at opening `"` of an unknown key whose first byte is NOT in `known_mask`.
// Returns:
//   0 = consumed closing '}' (*out_ptr points right after '}')
//   1 = stopped at a depth-1 key '"' whose first byte IS in known_mask (or outside 0x40..0x7F); *out_ptr = '"'
//   2 = fallback needed (whitespace after comma, near EOF, or invalid syntax); *out_ptr = safe resume point
__attribute__((target("avx512f,avx512bw,avx512vl,pclmul,bmi,bmi2,popcnt")))
static uint8_t dj_skip_unknown_fields_avx512(
    const uint8_t *p,
    const uint8_t *end,
    uint64_t known_mask,
    int32_t base_depth,
    int32_t max_depth,
    const uint8_t **out_ptr
) {
    const uint8_t *last_key_ptr = p;
    int32_t local_depth = 1;
    int32_t max_local = max_depth - (base_depth - 1);
    int prev_in_string = 0;
    int prev_escaped = 0;

    const __m512i cQuote = _mm512_set1_epi8(0x22);
    const __m512i cBS    = _mm512_set1_epi8(0x5C);
    const __m512i c20    = _mm512_set1_epi8(0x20);
    const __m512i cOpen  = _mm512_set1_epi8(0x7B);
    const __m512i cClose = _mm512_set1_epi8(0x7D);
    const __m512i cComma = _mm512_set1_epi8(0x2C);

    while (end - p >= 66) {
        __m512i v = _mm512_loadu_si512((const void *)p);
        uint64_t q_mask  = (uint64_t)_mm512_cmpeq_epi8_mask(v, cQuote);
        uint64_t bs_mask = (uint64_t)_mm512_cmpeq_epi8_mask(v, cBS);
        __m512i vo = _mm512_or_si512(v, c20);
        uint64_t raw_open  = (uint64_t)_mm512_cmpeq_epi8_mask(vo, cOpen);
        uint64_t raw_close = (uint64_t)_mm512_cmpeq_epi8_mask(vo, cClose);

        uint64_t valid_q = dj_compute_valid_quotes(q_mask, bs_mask, &prev_escaped);

        // Zero-PCLMUL fast path when nested inside a skipped container with no braces/brackets:
        if (local_depth > 1 && (raw_open | raw_close) == 0) {
            prev_in_string ^= (__builtin_popcountll(valid_q) & 1);
            p += 64;
            continue;
        }

        uint64_t str_mask = dj_prefix_xor_pclmul(valid_q);
        if (prev_in_string) str_mask = ~str_mask;
        prev_in_string = (int)(str_mask >> 63);
        uint64_t non_str = ~str_mask;

        uint64_t open_mask  = raw_open & non_str;
        uint64_t close_mask = raw_close & non_str;
        uint64_t comma_mask = (uint64_t)_mm512_cmpeq_epi8_mask(v, cComma) & non_str;

        if ((open_mask | close_mask) == 0) {
            if (local_depth == 1 && comma_mask != 0) {
                // Parallel check that EVERY comma in this 64B block is immediately followed by '"'
                uint64_t next_q = (q_mask >> 1) | ((uint64_t)(p[64] == 0x22) << 63);
                if (__builtin_expect((comma_mask & ~next_q) != 0, 0)) {
                    uint64_t bad = comma_mask & ~next_q;
                    // First verify any earlier commas before `bad` don't match known_mask
                    uint64_t before = comma_mask & (bad - 1);
                    while (before != 0) {
                        unsigned tz = (unsigned)__builtin_ctzll(before);
                        before &= before - 1;
                        uint8_t c = (uint8_t)(p[tz + 2] - 0x40);
                        if (c >= 64 || ((known_mask >> c) & 1ULL) != 0) {
                            *out_ptr = p + tz + 1;
                            return 1;
                        }
                    }
                    *out_ptr = p + __builtin_ctzll(bad) + 1;
                    return 2;
                }
                // Every comma is proven followed by '"'! Only check key first byte p[tz + 2]:
                uint64_t cm = comma_mask;
                while (cm != 0) {
                    unsigned tz = (unsigned)__builtin_ctzll(cm);
                    cm &= cm - 1;
                    uint8_t c = (uint8_t)(p[tz + 2] - 0x40);
                    if (__builtin_expect(c >= 64 || ((known_mask >> c) & 1ULL) != 0, 0)) {
                        *out_ptr = p + tz + 1;
                        return 1;
                    }
                    last_key_ptr = p + tz + 1;
                }
            }
            p += 64;
            continue;
        }

        // Fast path: single balanced nested `{...}` or `[...]` at depth 1 (`open < close`)!
        // Commas strictly between `open` and `close` are depth 2 and ignored!
        if (local_depth == 1 && open_mask != 0
            && (open_mask & (open_mask - 1)) == 0 && (close_mask & (close_mask - 1)) == 0
            && open_mask < close_mask && max_local >= 2) {
            uint64_t inner_mask = (close_mask - 1) ^ (open_mask - 1);
            uint64_t d1_commas = comma_mask & ~inner_mask;
            if (d1_commas != 0) {
                uint64_t next_q = (q_mask >> 1) | ((uint64_t)(p[64] == 0x22) << 63);
                if (__builtin_expect((d1_commas & ~next_q) != 0, 0)) {
                    uint64_t bad = d1_commas & ~next_q;
                    uint64_t before = d1_commas & (bad - 1);
                    while (before != 0) {
                        unsigned tz = (unsigned)__builtin_ctzll(before);
                        before &= before - 1;
                        uint8_t c = (uint8_t)(p[tz + 2] - 0x40);
                        if (c >= 64 || ((known_mask >> c) & 1ULL) != 0) {
                            *out_ptr = p + tz + 1;
                            return 1;
                        }
                    }
                    *out_ptr = p + __builtin_ctzll(bad) + 1;
                    return 2;
                }
                while (d1_commas != 0) {
                    unsigned tz = (unsigned)__builtin_ctzll(d1_commas);
                    d1_commas &= d1_commas - 1;
                    uint8_t c = (uint8_t)(p[tz + 2] - 0x40);
                    if (__builtin_expect(c >= 64 || ((known_mask >> c) & 1ULL) != 0, 0)) {
                        *out_ptr = p + tz + 1;
                        return 1;
                    }
                    last_key_ptr = p + tz + 1;
                }
            }
            p += 64;
            continue;
        }

        if (local_depth > 1) {
            int32_t cc = __builtin_popcountll(close_mask);
            int32_t oc = __builtin_popcountll(open_mask);
            if (local_depth > cc + 1 && (local_depth + oc) <= max_local) {
                local_depth = local_depth + oc - cc;
                p += 64;
                continue;
            }
        }

        uint64_t combined = open_mask | close_mask | comma_mask;
        while (combined != 0) {
            unsigned tz = (unsigned)__builtin_ctzll(combined);
            uint64_t bit = 1ULL << tz;
            combined &= combined - 1;
            if (comma_mask & bit) {
                if (local_depth == 1) {
                    const uint8_t *kp = p + tz + 1;
                    if (__builtin_expect(kp[0] != 0x22, 0)) {
                        *out_ptr = kp;
                        return 2;
                    }
                    uint8_t c = (uint8_t)(kp[1] - 0x40);
                    if (__builtin_expect(c >= 64 || ((known_mask >> c) & 1ULL) != 0, 0)) {
                        *out_ptr = kp;
                        return 1;
                    }
                    last_key_ptr = kp;
                }
            } else if (open_mask & bit) {
                local_depth += 1;
                if (__builtin_expect(local_depth > max_local, 0)) {
                    *out_ptr = last_key_ptr;
                    return 2;
                }
            } else {
                local_depth -= 1;
                if (local_depth == 0) {
                    if (__builtin_expect(p[tz] != 0x7D, 0)) {
                        *out_ptr = last_key_ptr;
                        return 2;
                    }
                    *out_ptr = p + tz + 1;
                    return 0;
                }
            }
        }
        p += 64;
    }

    *out_ptr = last_key_ptr;
    return 2;
}

__attribute__((target("avx2,pclmul,bmi,bmi2,popcnt")))
static uint8_t dj_skip_unknown_fields_avx2(
    const uint8_t *p,
    const uint8_t *end,
    uint64_t known_mask,
    int32_t base_depth,
    int32_t max_depth,
    const uint8_t **out_ptr
) {
    const uint8_t *last_key_ptr = p;
    int32_t local_depth = 1;
    int32_t max_local = max_depth - (base_depth - 1);
    int prev_in_string = 0;
    int prev_escaped = 0;

    const __m256i cQuote = _mm256_set1_epi8(0x22);
    const __m256i cBS    = _mm256_set1_epi8(0x5C);
    const __m256i c20    = _mm256_set1_epi8(0x20);
    const __m256i cOpen  = _mm256_set1_epi8(0x7B);
    const __m256i cClose = _mm256_set1_epi8(0x7D);
    const __m256i cComma = _mm256_set1_epi8(0x2C);

    while (end - p >= 66) {
        __m256i v0 = _mm256_loadu_si256((const __m256i *)(p + 0));
        __m256i v1 = _mm256_loadu_si256((const __m256i *)(p + 32));
        uint64_t q_mask = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v0, cQuote))
                        | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v1, cQuote)) << 32);
        uint64_t bs_mask = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v0, cBS))
                         | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v1, cBS)) << 32);
        __m256i o0 = _mm256_or_si256(v0, c20);
        __m256i o1 = _mm256_or_si256(v1, c20);
        uint64_t raw_open = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o0, cOpen))
                          | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o1, cOpen)) << 32);
        uint64_t raw_close = (uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o0, cClose))
                           | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(o1, cClose)) << 32);

        uint64_t valid_q = dj_compute_valid_quotes(q_mask, bs_mask, &prev_escaped);
        if (local_depth > 1 && (raw_open | raw_close) == 0) {
            prev_in_string ^= (__builtin_popcountll(valid_q) & 1);
            p += 64;
            continue;
        }

        uint64_t str_mask = dj_prefix_xor_pclmul(valid_q);
        if (prev_in_string) str_mask = ~str_mask;
        prev_in_string = (int)(str_mask >> 63);
        uint64_t non_str = ~str_mask;

        uint64_t open_mask = raw_open & non_str;
        uint64_t close_mask = raw_close & non_str;
        uint64_t comma_mask = ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v0, cComma))
                            | ((uint64_t)(uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(v1, cComma)) << 32)) & non_str;

        if ((open_mask | close_mask) == 0) {
            if (local_depth == 1 && comma_mask != 0) {
                uint64_t next_q = (q_mask >> 1) | ((uint64_t)(p[64] == 0x22) << 63);
                if (__builtin_expect((comma_mask & ~next_q) != 0, 0)) {
                    uint64_t bad = comma_mask & ~next_q;
                    uint64_t before = comma_mask & (bad - 1);
                    while (before != 0) {
                        unsigned tz = (unsigned)__builtin_ctzll(before);
                        before &= before - 1;
                        uint8_t c = (uint8_t)(p[tz + 2] - 0x40);
                        if (c >= 64 || ((known_mask >> c) & 1ULL) != 0) {
                            *out_ptr = p + tz + 1;
                            return 1;
                        }
                    }
                    *out_ptr = p + __builtin_ctzll(bad) + 1;
                    return 2;
                }
                while (comma_mask != 0) {
                    unsigned tz = (unsigned)__builtin_ctzll(comma_mask);
                    comma_mask &= comma_mask - 1;
                    uint8_t c = (uint8_t)(p[tz + 2] - 0x40);
                    if (__builtin_expect(c >= 64 || ((known_mask >> c) & 1ULL) != 0, 0)) {
                        *out_ptr = p + tz + 1;
                        return 1;
                    }
                    last_key_ptr = p + tz + 1;
                }
            }
            p += 64;
            continue;
        }

        uint64_t combined = open_mask | close_mask | comma_mask;
        while (combined != 0) {
            unsigned tz = (unsigned)__builtin_ctzll(combined);
            uint64_t bit = 1ULL << tz;
            combined &= combined - 1;
            if (comma_mask & bit) {
                if (local_depth == 1) {
                    const uint8_t *kp = p + tz + 1;
                    if (__builtin_expect(kp[0] != 0x22, 0)) { *out_ptr = kp; return 2; }
                    uint8_t c = (uint8_t)(kp[1] - 0x40);
                    if (__builtin_expect(c >= 64 || ((known_mask >> c) & 1ULL) != 0, 0)) {
                        *out_ptr = kp;
                        return 1;
                    }
                    last_key_ptr = kp;
                }
            } else if (open_mask & bit) {
                local_depth += 1;
                if (__builtin_expect(local_depth > max_local, 0)) {
                    *out_ptr = last_key_ptr;
                    return 2;
                }
            } else {
                local_depth -= 1;
                if (local_depth == 0) {
                    if (__builtin_expect(p[tz] != 0x7D, 0)) {
                        *out_ptr = last_key_ptr;
                        return 2;
                    }
                    *out_ptr = p + tz + 1;
                    return 0;
                }
            }
        }
        p += 64;
    }

    *out_ptr = last_key_ptr;
    return 2;
}

uint8_t dj_skip_unknown_fields_simd(
    const uint8_t *p,
    const uint8_t *end,
    uint64_t known_mask,
    int32_t base_depth,
    int32_t max_depth,
    const uint8_t **out_ptr
) {
    if (__builtin_expect(dj_cpu_tier == 3, 1)) {
        return dj_skip_unknown_fields_avx512(p, end, known_mask, base_depth, max_depth, out_ptr);
    }
    if (dj_cpu_tier == 2) {
        return dj_skip_unknown_fields_avx2(p, end, known_mask, base_depth, max_depth, out_ptr);
    }
    *out_ptr = p;
    return 2;
}

#else

const uint8_t *dj_skip_container_simd_fast(
    const uint8_t *p,
    const uint8_t *end,
    int32_t base_depth,
    int32_t max_depth,
    int32_t *out_err,
    const uint8_t **out_err_ptr
) {
    (void)p; (void)end; (void)base_depth; (void)max_depth;
    *out_err = -1;
    *out_err_ptr = p;
    return NULL;
}

uint8_t dj_skip_unknown_fields_simd(
    const uint8_t *p,
    const uint8_t *end,
    uint64_t known_mask,
    int32_t base_depth,
    int32_t max_depth,
    const uint8_t **out_ptr
) {
    (void)end; (void)known_mask; (void)base_depth; (void)max_depth;
    *out_ptr = p;
    return 2;
}

#endif
