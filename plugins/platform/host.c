// What Roc needs from its host, and lists of strings in and out of WebAssembly memory. A list
// crosses as each string's length (4 bytes, little-endian) followed by its bytes.
#include <stddef.h>
#include <stdint.h>

typedef struct { uint8_t *bytes; size_t cap; size_t len; } RocStr;
typedef struct { RocStr *items; size_t len; size_t cap; } RocList;

extern RocList goblin_commands(void);
extern RocList goblin_run(RocList input);

#define API_VERSION 2
#define SMALL 0x80000000u

// Memory is handed out in a line and all of it is taken back before the next call.
extern uint8_t __heap_base;
static uintptr_t top;

void *roc_alloc(size_t n, size_t align) {
    if (align < 8) align = 8;
    uintptr_t p = (top + align - 1) & ~(uintptr_t)(align - 1);
    if (p + n < p) __builtin_trap();
    top = p + n;
    size_t have = __builtin_wasm_memory_size(0) * 65536u;
    if (top > have && __builtin_wasm_memory_grow(0, (top - have + 65535u) / 65536u) == (size_t)-1) __builtin_trap();
    return (void *)p;
}
void roc_dealloc(void *p, size_t align) { (void)p; (void)align; }
void *roc_realloc(void *p, size_t n, size_t align) {
    uint8_t *to = roc_alloc(n, align);
    size_t most = (uintptr_t)to - (uintptr_t)p;
    __builtin_memcpy(to, p, n < most ? n : most);
    return to;
}
void roc_dbg(const uint8_t *b, size_t n) { (void)b; (void)n; }
void roc_expect_failed(const uint8_t *b, size_t n) { (void)b; (void)n; }
_Noreturn void roc_crashed(const uint8_t *b, size_t n) { (void)b; (void)n; __builtin_trap(); }

void *memcpy(void *to, const void *from, size_t n) {
    uint8_t *d = to; const uint8_t *s = from;
    while (n--) *d++ = *s++;
    return to;
}

// Room for Roc's two-word header, left zero: a count of zero marks data Roc must never free.
static void *constant(size_t n) {
    uint32_t *p = roc_alloc(n + 8, 8);
    p[0] = p[1] = 0;
    return p + 2;
}

static RocStr make_str(const uint8_t *b, uint32_t n) {
    RocStr s = {0};
    uint8_t *to = (uint8_t *)&s;
    if (n < sizeof s) to[sizeof s - 1] = 0x80 | n;
    else { to = s.bytes = constant(n); s.cap = (size_t)n << 1; s.len = n; }
    memcpy(to, b, n);
    return s;
}

static uint32_t out_len;

static const uint8_t *write_out(RocList list) {
    uint32_t n = 0;
    for (size_t i = 0; i < list.len; i++) {
        RocStr *s = &list.items[i];
        n += 4 + (s->len & SMALL ? ((uint8_t *)s)[11] & 0x7f : s->len);
    }
    uint8_t *out = roc_alloc(n, 8), *p = out;
    for (size_t i = 0; i < list.len; i++) {
        RocStr *s = &list.items[i];
        uint32_t len = s->len & SMALL ? ((uint8_t *)s)[11] & 0x7f : s->len;
        memcpy(p, &len, 4);
        memcpy(p + 4, s->len & SMALL ? (uint8_t *)s : s->bytes, len);
        p += 4 + len;
    }
    out_len = n;
    return out;
}

uint32_t plugin_api(void) { return API_VERSION; }
uint8_t *plugin_input(uint32_t n) { top = (uintptr_t)&__heap_base; return roc_alloc(n, 8); }
uint32_t plugin_output_len(void) { return out_len; }
const uint8_t *plugin_commands(void) { top = (uintptr_t)&__heap_base; return write_out(goblin_commands()); }

const uint8_t *plugin_run(const uint8_t *in, uint32_t size, uint32_t count) {
    const uint8_t *end = in + size;
    RocList list = { constant(count * sizeof(RocStr)), count, (size_t)count << 1 };
    for (uint32_t i = 0; i < count; i++) {
        uint32_t n;
        if (end - in < 4) __builtin_trap();
        memcpy(&n, in, 4);
        in += 4;
        if ((size_t)(end - in) < n) __builtin_trap();
        list.items[i] = make_str(in, n);
        in += n;
    }
    return write_out(goblin_run(list));
}
