#ifndef CDIRECTJSONSIMD_H
#define CDIRECTJSONSIMD_H

#include <stdint.h>
#include <stddef.h>

#if defined(__GNUC__) || defined(__clang__)
#define DJ_INLINE static __attribute__((always_inline)) inline
#else
#define DJ_INLINE static inline
#endif

DJ_INLINE uint64_t dj_pow10_u64(int n) {
    static const uint64_t t[8] = {
        1ULL, 10ULL, 100ULL, 1000ULL, 10000ULL, 100000ULL, 1000000ULL, 10000000ULL
    };
    return t[n];
}

DJ_INLINE double dj_pow10_f64(int n) {
    static const double t[23] = {
        1e0,  1e1,  1e2,  1e3,  1e4,  1e5,  1e6,  1e7,
        1e8,  1e9,  1e10, 1e11, 1e12, 1e13, 1e14, 1e15,
        1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22
    };
    return t[n];
}

DJ_INLINE uint64_t dj_mask24_w0(int len) {
    static const uint64_t t[24] = {
        0x0000000000000000ULL, 0x00000000000000FFULL, 0x000000000000FFFFULL, 0x0000000000FFFFFFULL,
        0x00000000FFFFFFFFULL, 0x000000FFFFFFFFFFULL, 0x0000FFFFFFFFFFFFULL, 0x00FFFFFFFFFFFFFFULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL
    };
    return t[len];
}

DJ_INLINE uint64_t dj_mask24_w1(int len) {
    static const uint64_t t[24] = {
        0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL,
        0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL,
        0x0000000000000000ULL, 0x00000000000000FFULL, 0x000000000000FFFFULL, 0x0000000000FFFFFFULL,
        0x00000000FFFFFFFFULL, 0x000000FFFFFFFFFFULL, 0x0000FFFFFFFFFFFFULL, 0x00FFFFFFFFFFFFFFULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL
    };
    return t[len];
}

DJ_INLINE uint64_t dj_mask24_w2(int len) {
    static const uint64_t t[24] = {
        0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL,
        0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL,
        0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL,
        0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL,
        0x0000000000000000ULL, 0x00000000000000FFULL, 0x000000000000FFFFULL, 0x0000000000FFFFFFULL,
        0x00000000FFFFFFFFULL, 0x000000FFFFFFFFFFULL, 0x0000FFFFFFFFFFFFULL, 0x00FFFFFFFFFFFFFFULL
    };
    return t[len];
}

#if defined(__x86_64__) || defined(_M_X64)
#include <emmintrin.h>
#if defined(__AVX2__)
#include <immintrin.h>
#endif

DJ_INLINE uint16_t dj_string_fast_stop_mask16(const uint8_t *p) {
    __m128i v = _mm_loadu_si128((const __m128i *)p);
    // Signed int8_t < 0x20 flags BOTH control chars (0x00..0x1F) AND non-ASCII (>= 0x80)
    __m128i m_ctrl_utf8 = _mm_cmpgt_epi8(_mm_set1_epi8(0x20), v);
    __m128i m_quote = _mm_cmpeq_epi8(v, _mm_set1_epi8(0x22));
    __m128i m_bs = _mm_cmpeq_epi8(v, _mm_set1_epi8(0x5C));
    __m128i m = _mm_or_si128(_mm_or_si128(m_quote, m_bs), m_ctrl_utf8);
    return (uint16_t)_mm_movemask_epi8(m);
}

DJ_INLINE uint32_t dj_string_fast_stop_mask32(const uint8_t *p) {
#if defined(__AVX2__)
    __m256i v = _mm256_loadu_si256((const __m256i *)p);
    __m256i m_ctrl_utf8 = _mm256_cmpgt_epi8(_mm256_set1_epi8(0x20), v);
    __m256i m_quote = _mm256_cmpeq_epi8(v, _mm256_set1_epi8(0x22));
    __m256i m_bs = _mm256_cmpeq_epi8(v, _mm256_set1_epi8(0x5C));
    __m256i m = _mm256_or_si256(_mm256_or_si256(m_quote, m_bs), m_ctrl_utf8);
    return (uint32_t)_mm256_movemask_epi8(m);
#else
    __m128i c20 = _mm_set1_epi8(0x20);
    __m128i c22 = _mm_set1_epi8(0x22);
    __m128i c5c = _mm_set1_epi8(0x5C);
    __m128i v0 = _mm_loadu_si128((const __m128i *)p);
    __m128i v1 = _mm_loadu_si128((const __m128i *)(p + 16));
    __m128i m0 = _mm_or_si128(_mm_or_si128(_mm_cmpeq_epi8(v0, c22), _mm_cmpeq_epi8(v0, c5c)), _mm_cmpgt_epi8(c20, v0));
    __m128i m1 = _mm_or_si128(_mm_or_si128(_mm_cmpeq_epi8(v1, c22), _mm_cmpeq_epi8(v1, c5c)), _mm_cmpgt_epi8(c20, v1));
    return (uint32_t)(uint16_t)_mm_movemask_epi8(m0) | ((uint32_t)(uint16_t)_mm_movemask_epi8(m1) << 16);
#endif
}

// Unsigned < 0x20 OR == '"' OR == '\\' (allows UTF-8 >= 0x80)
DJ_INLINE uint16_t dj_string_special_mask16(const uint8_t *p) {
    __m128i v = _mm_loadu_si128((const __m128i *)p);
    __m128i m_ctrl = _mm_cmpeq_epi8(_mm_min_epu8(v, _mm_set1_epi8(0x1F)), v);
    __m128i m_quote = _mm_cmpeq_epi8(v, _mm_set1_epi8(0x22));
    __m128i m_bs = _mm_cmpeq_epi8(v, _mm_set1_epi8(0x5C));
    __m128i m = _mm_or_si128(_mm_or_si128(m_quote, m_bs), m_ctrl);
    return (uint16_t)_mm_movemask_epi8(m);
}

DJ_INLINE uint32_t dj_string_special_mask32(const uint8_t *p) {
#if defined(__AVX2__)
    __m256i v = _mm256_loadu_si256((const __m256i *)p);
    __m256i m_ctrl = _mm256_cmpeq_epi8(_mm256_min_epu8(v, _mm256_set1_epi8(0x1F)), v);
    __m256i m_quote = _mm256_cmpeq_epi8(v, _mm256_set1_epi8(0x22));
    __m256i m_bs = _mm256_cmpeq_epi8(v, _mm256_set1_epi8(0x5C));
    __m256i m = _mm256_or_si256(_mm256_or_si256(m_quote, m_bs), m_ctrl);
    return (uint32_t)_mm256_movemask_epi8(m);
#else
    __m128i c1f = _mm_set1_epi8(0x1F);
    __m128i c22 = _mm_set1_epi8(0x22);
    __m128i c5c = _mm_set1_epi8(0x5C);
    __m128i v0 = _mm_loadu_si128((const __m128i *)p);
    __m128i v1 = _mm_loadu_si128((const __m128i *)(p + 16));
    __m128i m0 = _mm_or_si128(_mm_or_si128(_mm_cmpeq_epi8(v0, c22), _mm_cmpeq_epi8(v0, c5c)), _mm_cmpeq_epi8(_mm_min_epu8(v0, c1f), v0));
    __m128i m1 = _mm_or_si128(_mm_or_si128(_mm_cmpeq_epi8(v1, c22), _mm_cmpeq_epi8(v1, c5c)), _mm_cmpeq_epi8(_mm_min_epu8(v1, c1f), v1));
    return (uint32_t)(uint16_t)_mm_movemask_epi8(m0) | ((uint32_t)(uint16_t)_mm_movemask_epi8(m1) << 16);
#endif
}

DJ_INLINE uint16_t dj_non_ws_mask16(const uint8_t *p) {
    __m128i v = _mm_loadu_si128((const __m128i *)p);
    __m128i ws = _mm_or_si128(
        _mm_or_si128(_mm_cmpeq_epi8(v, _mm_set1_epi8(0x20)), _mm_cmpeq_epi8(v, _mm_set1_epi8(0x0A))),
        _mm_or_si128(_mm_cmpeq_epi8(v, _mm_set1_epi8(0x0D)), _mm_cmpeq_epi8(v, _mm_set1_epi8(0x09)))
    );
    return (uint16_t)(~_mm_movemask_epi8(ws) & 0xFFFF);
}

DJ_INLINE uint16_t dj_has_non_ascii16(const uint8_t *p) {
    __m128i v = _mm_loadu_si128((const __m128i *)p);
    return (uint16_t)_mm_movemask_epi8(v);
}

typedef struct {
    uint64_t quote;
    uint64_t bs;
    uint64_t open;
    uint64_t close;
    uint64_t comma;
} dj_struct64_t;

DJ_INLINE dj_struct64_t dj_simd64_structural(const uint8_t *p, int include_commas) {
    __m128i v0 = _mm_loadu_si128((const __m128i *)(p + 0));
    __m128i v1 = _mm_loadu_si128((const __m128i *)(p + 16));
    __m128i v2 = _mm_loadu_si128((const __m128i *)(p + 32));
    __m128i v3 = _mm_loadu_si128((const __m128i *)(p + 48));

    __m128i cQuote = _mm_set1_epi8(0x22);
    __m128i cBS = _mm_set1_epi8(0x5C);
    __m128i c20 = _mm_set1_epi8(0x20);
    __m128i cOpen = _mm_set1_epi8(0x7B);  // '{' (0x7B) or '[' (0x5B) after | 0x20
    __m128i cClose = _mm_set1_epi8(0x7D); // '}' (0x7D) or ']' (0x5D) after | 0x20

    dj_struct64_t out;
    out.quote = (uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v0, cQuote))
              | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v1, cQuote)) << 16)
              | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v2, cQuote)) << 32)
              | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v3, cQuote)) << 48);

    out.bs = (uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v0, cBS))
           | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v1, cBS)) << 16)
           | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v2, cBS)) << 32)
           | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v3, cBS)) << 48);

    __m128i o0 = _mm_or_si128(v0, c20);
    __m128i o1 = _mm_or_si128(v1, c20);
    __m128i o2 = _mm_or_si128(v2, c20);
    __m128i o3 = _mm_or_si128(v3, c20);

    out.open = (uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o0, cOpen))
             | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o1, cOpen)) << 16)
             | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o2, cOpen)) << 32)
             | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o3, cOpen)) << 48);

    out.close = (uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o0, cClose))
              | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o1, cClose)) << 16)
              | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o2, cClose)) << 32)
              | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o3, cClose)) << 48);

    if (include_commas) {
        __m128i cComma = _mm_set1_epi8(0x2C);
        out.comma = (uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v0, cComma))
                  | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v1, cComma)) << 16)
                  | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v2, cComma)) << 32)
                  | ((uint64_t)(uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v3, cComma)) << 48);
    } else {
        out.comma = 0;
    }
    return out;
}

typedef struct {
    uint16_t quote;
    uint16_t bs;
    uint16_t open;
    uint16_t close;
} dj_struct16_t;

DJ_INLINE dj_struct16_t dj_simd16_structural(const uint8_t *p) {
    __m128i v = _mm_loadu_si128((const __m128i *)p);
    __m128i o = _mm_or_si128(v, _mm_set1_epi8(0x20));
    dj_struct16_t out;
    out.quote = (uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v, _mm_set1_epi8(0x22)));
    out.bs = (uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(v, _mm_set1_epi8(0x5C)));
    out.open = (uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o, _mm_set1_epi8(0x7B)));
    out.close = (uint16_t)_mm_movemask_epi8(_mm_cmpeq_epi8(o, _mm_set1_epi8(0x7D)));
    return out;
}

// Fast copy + escape check for 16 bytes (returns 0 if clean, non-zero if escape needed)
DJ_INLINE int dj_copy_check_escape16(const uint8_t *src, uint8_t *dst) {
    __m128i v = _mm_loadu_si128((const __m128i *)src);
    __m128i m_ctrl = _mm_cmpeq_epi8(_mm_min_epu8(v, _mm_set1_epi8(0x1F)), v);
    __m128i m_quote = _mm_cmpeq_epi8(v, _mm_set1_epi8(0x22));
    __m128i m_bs = _mm_cmpeq_epi8(v, _mm_set1_epi8(0x5C));
    int mask = _mm_movemask_epi8(_mm_or_si128(_mm_or_si128(m_quote, m_bs), m_ctrl));
    if (mask != 0) return mask;
    _mm_storeu_si128((__m128i *)dst, v);
    return 0;
}

DJ_INLINE int dj_copy_check_escape32(const uint8_t *src, uint8_t *dst) {
    __m128i c1f = _mm_set1_epi8(0x1F);
    __m128i c22 = _mm_set1_epi8(0x22);
    __m128i c5c = _mm_set1_epi8(0x5C);
    __m128i v0 = _mm_loadu_si128((const __m128i *)src);
    __m128i v1 = _mm_loadu_si128((const __m128i *)(src + 16));
    __m128i m0 = _mm_or_si128(_mm_or_si128(_mm_cmpeq_epi8(v0, c22), _mm_cmpeq_epi8(v0, c5c)), _mm_cmpeq_epi8(_mm_min_epu8(v0, c1f), v0));
    __m128i m1 = _mm_or_si128(_mm_or_si128(_mm_cmpeq_epi8(v1, c22), _mm_cmpeq_epi8(v1, c5c)), _mm_cmpeq_epi8(_mm_min_epu8(v1, c1f), v1));
    int mask = _mm_movemask_epi8(_mm_or_si128(m0, m1));
    if (mask != 0) return mask;
    _mm_storeu_si128((__m128i *)dst, v0);
    _mm_storeu_si128((__m128i *)(dst + 16), v1);
    return 0;
}

#elif defined(__aarch64__)
#include <arm_neon.h>

static inline uint16_t dj_neon_movemask16(uint8x16_t m) {
    static const uint8_t bits[16] = {1, 2, 4, 8, 16, 32, 64, 128, 1, 2, 4, 8, 16, 32, 64, 128};
    uint8x16_t t = vandq_u8(m, vld1q_u8(bits));
    return (uint16_t)vaddv_u8(vget_low_u8(t)) | ((uint16_t)vaddv_u8(vget_high_u8(t)) << 8);
}

static inline uint64_t dj_neon_movemask64(uint8x16_t m0, uint8x16_t m1, uint8x16_t m2, uint8x16_t m3) {
    static const uint8_t bits[16] = {1, 2, 4, 8, 16, 32, 64, 128, 1, 2, 4, 8, 16, 32, 64, 128};
    uint8x16_t bm = vld1q_u8(bits);
    uint8x16_t t0 = vandq_u8(m0, bm);
    uint8x16_t t1 = vandq_u8(m1, bm);
    uint8x16_t t2 = vandq_u8(m2, bm);
    uint8x16_t t3 = vandq_u8(m3, bm);
    uint8x16_t s0 = vpaddq_u8(t0, t1);
    uint8x16_t s1 = vpaddq_u8(t2, t3);
    s0 = vpaddq_u8(s0, s1);
    s0 = vpaddq_u8(s0, s0);
    return vgetq_lane_u64(vreinterpretq_u64_u8(s0), 0);
}

static inline uint16_t dj_string_fast_stop_mask16(const uint8_t *p) {
    uint8x16_t v = vld1q_u8(p);
    uint8x16_t m = vorrq_u8(
        vorrq_u8(vceqq_u8(v, vdupq_n_u8(0x22)), vceqq_u8(v, vdupq_n_u8(0x5C))),
        vcltq_s8(vreinterpretq_s8_u8(v), vdupq_n_s8(0x20))
    );
    return dj_neon_movemask16(m);
}

DJ_INLINE uint32_t dj_string_fast_stop_mask32(const uint8_t *p) {
    return (uint32_t)dj_string_fast_stop_mask16(p) | ((uint32_t)dj_string_fast_stop_mask16(p + 16) << 16);
}

DJ_INLINE uint16_t dj_string_special_mask16(const uint8_t *p) {
    uint8x16_t v = vld1q_u8(p);
    uint8x16_t m = vorrq_u8(
        vorrq_u8(vceqq_u8(v, vdupq_n_u8(0x22)), vceqq_u8(v, vdupq_n_u8(0x5C))),
        vcltq_u8(v, vdupq_n_u8(0x20))
    );
    return dj_neon_movemask16(m);
}

DJ_INLINE uint32_t dj_string_special_mask32(const uint8_t *p) {
    return (uint32_t)dj_string_special_mask16(p) | ((uint32_t)dj_string_special_mask16(p + 16) << 16);
}

DJ_INLINE uint16_t dj_non_ws_mask16(const uint8_t *p) {
    uint8x16_t v = vld1q_u8(p);
    uint8x16_t ws = vorrq_u8(
        vorrq_u8(vceqq_u8(v, vdupq_n_u8(0x20)), vceqq_u8(v, vdupq_n_u8(0x0A))),
        vorrq_u8(vceqq_u8(v, vdupq_n_u8(0x0D)), vceqq_u8(v, vdupq_n_u8(0x09)))
    );
    return (uint16_t)(~dj_neon_movemask16(ws) & 0xFFFF);
}

DJ_INLINE uint16_t dj_has_non_ascii16(const uint8_t *p) {
    uint8x16_t v = vld1q_u8(p);
    return dj_neon_movemask16(vcltq_s8(vreinterpretq_s8_u8(v), vdupq_n_s8(0)));
}

typedef struct {
    uint64_t quote;
    uint64_t bs;
    uint64_t open;
    uint64_t close;
    uint64_t comma;
} dj_struct64_t;

DJ_INLINE dj_struct64_t dj_simd64_structural(const uint8_t *p, int include_commas) {
    uint8x16_t v0 = vld1q_u8(p + 0);
    uint8x16_t v1 = vld1q_u8(p + 16);
    uint8x16_t v2 = vld1q_u8(p + 32);
    uint8x16_t v3 = vld1q_u8(p + 48);
    uint8x16_t cQuote = vdupq_n_u8(0x22);
    uint8x16_t cBS = vdupq_n_u8(0x5C);
    uint8x16_t c20 = vdupq_n_u8(0x20);
    uint8x16_t cOpen = vdupq_n_u8(0x7B);
    uint8x16_t cClose = vdupq_n_u8(0x7D);
    dj_struct64_t out;
    out.quote = dj_neon_movemask64(vceqq_u8(v0, cQuote), vceqq_u8(v1, cQuote), vceqq_u8(v2, cQuote), vceqq_u8(v3, cQuote));
    out.bs = dj_neon_movemask64(vceqq_u8(v0, cBS), vceqq_u8(v1, cBS), vceqq_u8(v2, cBS), vceqq_u8(v3, cBS));
    uint8x16_t o0 = vorrq_u8(v0, c20), o1 = vorrq_u8(v1, c20), o2 = vorrq_u8(v2, c20), o3 = vorrq_u8(v3, c20);
    out.open = dj_neon_movemask64(vceqq_u8(o0, cOpen), vceqq_u8(o1, cOpen), vceqq_u8(o2, cOpen), vceqq_u8(o3, cOpen));
    out.close = dj_neon_movemask64(vceqq_u8(o0, cClose), vceqq_u8(o1, cClose), vceqq_u8(o2, cClose), vceqq_u8(o3, cClose));
    if (include_commas) {
        uint8x16_t cComma = vdupq_n_u8(0x2C);
        out.comma = dj_neon_movemask64(vceqq_u8(v0, cComma), vceqq_u8(v1, cComma), vceqq_u8(v2, cComma), vceqq_u8(v3, cComma));
    } else {
        out.comma = 0;
    }
    return out;
}

typedef struct {
    uint16_t quote;
    uint16_t bs;
    uint16_t open;
    uint16_t close;
} dj_struct16_t;

DJ_INLINE dj_struct16_t dj_simd16_structural(const uint8_t *p) {
    uint8x16_t v = vld1q_u8(p);
    uint8x16_t o = vorrq_u8(v, vdupq_n_u8(0x20));
    dj_struct16_t out;
    out.quote = dj_neon_movemask16(vceqq_u8(v, vdupq_n_u8(0x22)));
    out.bs = dj_neon_movemask16(vceqq_u8(v, vdupq_n_u8(0x5C)));
    out.open = dj_neon_movemask16(vceqq_u8(o, vdupq_n_u8(0x7B)));
    out.close = dj_neon_movemask16(vceqq_u8(o, vdupq_n_u8(0x7D)));
    return out;
}

DJ_INLINE int dj_copy_check_escape16(const uint8_t *src, uint8_t *dst) {
    uint8x16_t v = vld1q_u8(src);
    uint8x16_t m = vorrq_u8(
        vorrq_u8(vceqq_u8(v, vdupq_n_u8(0x22)), vceqq_u8(v, vdupq_n_u8(0x5C))),
        vcltq_u8(v, vdupq_n_u8(0x20))
    );
    uint64x2_t pair = vreinterpretq_u64_u8(m);
    if ((vgetq_lane_u64(pair, 0) | vgetq_lane_u64(pair, 1)) != 0) return 1;
    vst1q_u8(dst, v);
    return 0;
}

DJ_INLINE int dj_copy_check_escape32(const uint8_t *src, uint8_t *dst) {
    uint8x16_t v0 = vld1q_u8(src);
    uint8x16_t v1 = vld1q_u8(src + 16);
    uint8x16_t c22 = vdupq_n_u8(0x22), c5c = vdupq_n_u8(0x5C), c20 = vdupq_n_u8(0x20);
    uint8x16_t m0 = vorrq_u8(vorrq_u8(vceqq_u8(v0, c22), vceqq_u8(v0, c5c)), vcltq_u8(v0, c20));
    uint8x16_t m1 = vorrq_u8(vorrq_u8(vceqq_u8(v1, c22), vceqq_u8(v1, c5c)), vcltq_u8(v1, c20));
    uint64x2_t pair = vreinterpretq_u64_u8(vorrq_u8(m0, m1));
    if ((vgetq_lane_u64(pair, 0) | vgetq_lane_u64(pair, 1)) != 0) return 1;
    vst1q_u8(dst, v0);
    vst1q_u8(dst + 16, v1);
    return 0;
}

#else

static inline uint16_t dj_string_fast_stop_mask16(const uint8_t *p) {
    uint16_t r = 0;
    for (int i = 0; i < 16; ++i) {
        uint8_t b = p[i];
        if (b < 0x20 || b >= 0x80 || b == 0x22 || b == 0x5C) r |= (uint16_t)(1u << i);
    }
    return r;
}
DJ_INLINE uint32_t dj_string_fast_stop_mask32(const uint8_t *p) {
    return (uint32_t)dj_string_fast_stop_mask16(p) | ((uint32_t)dj_string_fast_stop_mask16(p + 16) << 16);
}
DJ_INLINE uint16_t dj_string_special_mask16(const uint8_t *p) {
    uint16_t r = 0;
    for (int i = 0; i < 16; ++i) {
        uint8_t b = p[i];
        if (b < 0x20 || b == 0x22 || b == 0x5C) r |= (uint16_t)(1u << i);
    }
    return r;
}
DJ_INLINE uint32_t dj_string_special_mask32(const uint8_t *p) {
    return (uint32_t)dj_string_special_mask16(p) | ((uint32_t)dj_string_special_mask16(p + 16) << 16);
}
DJ_INLINE uint16_t dj_non_ws_mask16(const uint8_t *p) {
    uint16_t r = 0;
    for (int i = 0; i < 16; ++i) {
        uint8_t b = p[i];
        if (b != 0x20 && b != 0x0A && b != 0x0D && b != 0x09) r |= (uint16_t)(1u << i);
    }
    return r;
}
DJ_INLINE uint16_t dj_has_non_ascii16(const uint8_t *p) {
    uint16_t r = 0;
    for (int i = 0; i < 16; ++i) if (p[i] >= 0x80) r |= (uint16_t)(1u << i);
    return r;
}
typedef struct { uint64_t quote, bs, open, close, comma; } dj_struct64_t;
DJ_INLINE dj_struct64_t dj_simd64_structural(const uint8_t *p, int include_commas) {
    dj_struct64_t out = {0, 0, 0, 0, 0};
    for (int i = 0; i < 64; ++i) {
        uint8_t b = p[i];
        uint64_t bit = 1ULL << i;
        if (b == 0x22) out.quote |= bit;
        else if (b == 0x5C) out.bs |= bit;
        else if ((b | 0x20) == 0x7B) out.open |= bit;
        else if ((b | 0x20) == 0x7D) out.close |= bit;
        else if (include_commas && b == 0x2C) out.comma |= bit;
    }
    return out;
}
typedef struct { uint16_t quote, bs, open, close; } dj_struct16_t;
DJ_INLINE dj_struct16_t dj_simd16_structural(const uint8_t *p) {
    dj_struct16_t out = {0, 0, 0, 0};
    for (int i = 0; i < 16; ++i) {
        uint8_t b = p[i];
        uint16_t bit = (uint16_t)(1u << i);
        if (b == 0x22) out.quote |= bit;
        else if (b == 0x5C) out.bs |= bit;
        else if ((b | 0x20) == 0x7B) out.open |= bit;
        else if ((b | 0x20) == 0x7D) out.close |= bit;
    }
    return out;
}
DJ_INLINE int dj_copy_check_escape16(const uint8_t *src, uint8_t *dst) {
    if (dj_string_special_mask16(src) != 0) return 1;
    for (int i = 0; i < 16; ++i) dst[i] = src[i];
    return 0;
}
DJ_INLINE int dj_copy_check_escape32(const uint8_t *src, uint8_t *dst) {
    if (dj_string_special_mask32(src) != 0) return 1;
    for (int i = 0; i < 32; ++i) dst[i] = src[i];
    return 0;
}
#endif

const uint8_t *dj_skip_container_simd_fast(
    const uint8_t *p,
    const uint8_t *end,
    int32_t base_depth,
    int32_t max_depth,
    int32_t *out_err,
    const uint8_t **out_err_ptr
);

uint8_t dj_skip_unknown_fields_simd(
    const uint8_t *p,
    const uint8_t *end,
    uint64_t known_mask,
    int32_t base_depth,
    int32_t max_depth,
    const uint8_t **out_ptr
);

#endif /* CDIRECTJSONSIMD_H */
