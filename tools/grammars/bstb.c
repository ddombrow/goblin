// Writes a tree-sitter grammar as the table file Blood's tree_sitter package loads ("BSTB" 2).
// Compiled against one grammar's generated parser.c by build.py; never part of goblin itself.
//
// Nearly everything is data that parser.c already holds. The lexer is code, so its macros are
// redefined to report which state a character leads to, and every state is asked about every
// character that could make a difference.
#include <stdio.h>
#include <string.h>
#include "tree_sitter/parser.h"

#ifdef OLD_HEADER  // Grammars generated before ABI 15 lack a few names.
#define abi_version version
#define TSMapSlice TSFieldMapSlice
#define NEW(field, otherwise) otherwise
typedef struct { uint16_t lex_state, external_lex_state, reserved_word_set_id; } TSLexerMode;
#else
#define NEW(field, otherwise) field
#endif

#undef START_LEXER
#undef ADVANCE
#undef ADVANCE_MAP
#undef SKIP
#undef ACCEPT_TOKEN
#undef END_STATE
#define NONE 65535
static int next_state_seen;
#define START_LEXER() bool result = false; UNUSED bool eof = false; int32_t lookahead = lexer->lookahead;
#define ADVANCE(s) { next_state_seen = (s); return result; }
#define SKIP(s) { next_state_seen = (s) | 0x8000; return result; }
#define ADVANCE_MAP(...) { static const uint16_t map[] = { __VA_ARGS__ }; \
    for (uint32_t i = 0; i < sizeof map / sizeof map[0]; i += 2) if (map[i] == lookahead) ADVANCE(map[i + 1]) }
#define ACCEPT_TOKEN(s) result = true; lexer->result_symbol = (s);
#define END_STATE() return result;

#include "parser.c"
#include "breaks.h"  // BREAKS: characters past ASCII where some state may change its mind, ascending
extern const TSLanguage *GRAMMAR(void);

typedef struct { uint8_t *b; size_t n, cap; } Buf;
static void put(Buf *b, const void *p, size_t n) {
    if (b->n + n > b->cap) { b->cap = (b->n + n) * 2; b->b = realloc(b->b, b->cap); if (!b->b) abort(); }
    memcpy(b->b + b->n, p, n); b->n += n;
}
static void u8(Buf *b, unsigned v) { uint8_t x = v; put(b, &x, 1); }
static void u16(Buf *b, unsigned v) { u8(b, v & 255); u8(b, v >> 8 & 255); }
static void u32(Buf *b, uint32_t v) { u16(b, v & 65535); u16(b, v >> 16); }
static void str(Buf *b, const char *s) { size_t n = s ? strlen(s) : 0; u16(b, n); put(b, s, n); }

typedef bool (*LexFn)(TSLexer *, TSStateId);
static bool at_eof;
static bool is_eof(const TSLexer *l) { (void)l; return at_eof; }
static unsigned accepted;
static unsigned first_twin = NONE;
static unsigned twin_of(unsigned state);
static int probe(LexFn fn, unsigned state, int32_t c, bool eof) {
    if (state >= first_twin) { int a = probe(fn, twin_of(state), c, eof); accepted = NONE; return a; }
    TSLexer l = { .lookahead = c, .eof = is_eof };
    at_eof = eof; next_state_seen = NONE;
    accepted = fn(&l, state) ? l.result_symbol : NONE;
    return next_state_seen;
}

// Blood's loader refuses a state to start lexing in that has already accepted a token, that is, a
// token that may be empty (Go's raw string contents). Such a state gets a twin that accepts nothing.
static unsigned twins[64], twin_count;
static unsigned twin_of(unsigned state) { return twins[state - first_twin]; }
static unsigned count_states(LexFn fn, unsigned states) {
    size_t breaks = sizeof BREAKS / sizeof BREAKS[0];
    #define SEE(a) do { int x_ = (a); if (x_ != NONE && (x_ & 0x7fff) >= (int)states) states = (x_ & 0x7fff) + 1; } while (0)
    for (unsigned i = 0; i < states; i++) {
        SEE(probe(fn, i, 0, true));
        for (int c = 0; c < 128; c++) SEE(probe(fn, i, c, false));
        for (size_t k = 0; k < breaks; k++) SEE(probe(fn, i, BREAKS[k], false));
    }
    return states;
}

typedef struct { uint32_t states, runs, ranges; Buf out; } Dfa;
static Dfa dfa(LexFn fn, unsigned states) {
    Dfa d = {0}; Buf s = {0}, r = {0}, g = {0};
    size_t breaks = sizeof BREAKS / sizeof BREAKS[0];
    if (!fn) return d;
    for (unsigned i = 0; i < states; i++) {
        int eof = probe(fn, i, 0, true);
        u16(&s, accepted); u16(&s, eof);
        uint32_t run0 = d.runs, range0 = d.ranges;
        for (int c = 0; c < 128;) {
            int a = probe(fn, i, c, false), from = c;
            while (++c < 128 && probe(fn, i, c, false) == a) {}
            if (a != NONE) { u8(&r, from); u8(&r, c - 1); u16(&r, a); d.runs++; }
        }
        int first = probe(fn, i, BREAKS[0], false); bool same = true;
        for (size_t k = 0; k < breaks; k++) { int a = probe(fn, i, BREAKS[k], false); same &= a == first; }
        u16(&s, same ? (unsigned)first : 65534); u16(&s, 0);
        for (size_t k = 0; !same && k < breaks;) {
            int a = probe(fn, i, BREAKS[k], false); size_t from = k;
            while (++k < breaks && probe(fn, i, BREAKS[k], false) == a) {}
            if (a != NONE) { u32(&g, BREAKS[from]); u32(&g, k < breaks ? BREAKS[k] - 1 : 0x10FFFF); u16(&g, a); u16(&g, 0); d.ranges++; }
        }
        u32(&s, range0); u32(&s, d.ranges - range0); u32(&s, run0); u32(&s, d.runs - run0);
    }
    d.states = states;
    put(&d.out, s.b, s.n); put(&d.out, r.b, r.n); put(&d.out, g.b, g.n);
    return d;
}

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    const TSLanguage *l = GRAMMAR();
    if (l->abi_version != 14 && l->abi_version != 15) { fprintf(stderr, "unsupported ABI %u\n", l->abi_version); return 1; }
    uint32_t names = l->symbol_count + l->alias_count, small = l->state_count - l->large_state_count;
    Buf b = {0};

    // Parse tables. The entries index parse_actions, whose end is found by walking what they use.
    Buf large = {0}; uint32_t large_words = 0, last_action = 0, small_len = 0;
    size_t cells = (size_t)l->large_state_count * l->symbol_count;
    #define USES(sym, v) do { if ((sym) < l->token_count && (v) > last_action) last_action = (v); } while (0)
    for (size_t i = 0; i < cells;) {
        unsigned v = l->parse_table[i];
        USES(i % l->symbol_count, v);
        if (v) { u16(&large, v); large_words++; i++; continue; }
        unsigned n = 0;
        while (i < cells && !l->parse_table[i] && n < 65535) { i++; n++; }
        u16(&large, 0); u16(&large, n); large_words += 2;
    }
    for (uint32_t s = 0; s < small; s++) {
        uint32_t at = l->small_parse_table_map[s]; const uint16_t *t = l->small_parse_table;
        for (unsigned g = t[at++]; g; g--) {
            unsigned v = t[at++], n = t[at++];
            while (n--) { USES(t[at], v); at++; }
        }
        if (at > small_len) small_len = at;
    }
    uint32_t entries = last_action + 1, items = 0;
    Buf heads = {0}, acts = {0};
    for (uint32_t i = 0; i < entries;) {
        unsigned n = l->parse_actions[i].entry.count;
        u32(&heads, items); u8(&heads, n); u8(&heads, l->parse_actions[i].entry.reusable); u16(&heads, 0);
        for (unsigned k = 1; k <= n; k++) {
            TSParseAction a = l->parse_actions[i + k].action;
            u8(&acts, a.type);
            if (a.type == TSParseActionTypeShift) { u8(&acts, a.shift.extra | a.shift.repetition << 1); u16(&acts, a.shift.state); u16(&acts, 0); u16(&acts, 0); }
            else if (a.type == TSParseActionTypeReduce) { u8(&acts, a.reduce.child_count); u16(&acts, a.reduce.symbol); u16(&acts, a.reduce.production_id); u16(&acts, (uint16_t)a.reduce.dynamic_precedence); }
            else { u8(&acts, 0); u16(&acts, 0); u16(&acts, 0); u16(&acts, 0); }
            // An action's own slot is never looked up, but slots keep their numbers.
            if (i + k < entries) { u32(&heads, 0); u32(&heads, 0); }
            items++;
        }
        i += n + 1;
    }

    uint32_t fields = 0;
    for (uint32_t i = 0; l->field_count && i < l->production_id_count; i++) {
        uint32_t end = l->field_map_slices[i].index + l->field_map_slices[i].length;
        if (end > fields) fields = end;
    }
    uint32_t lex = 1, ext = 0, words = 0;
    for (uint32_t i = 0; i < l->state_count; i++) {
        unsigned at = l->abi_version >= 15 ? ((const TSLexerMode *)l->lex_modes)[i].lex_state : ((const TSLexMode *)l->lex_modes)[i].lex_state;
        if (at != NONE && at >= lex) lex = at + 1;
    }
    // States are numbered from 0 without gaps, so the highest one reached gives the count.
    lex = count_states(l->lex_fn, lex);
    unsigned kw_states = l->keyword_lex_fn ? count_states(l->keyword_lex_fn, 1) : 0;
    Buf modes = {0};
    for (uint32_t i = 0; i < l->state_count; i++) {
        TSLexerMode m = {0};
        if (l->abi_version >= 15) m = ((const TSLexerMode *)l->lex_modes)[i];
        else { TSLexMode o = ((const TSLexMode *)l->lex_modes)[i]; m.lex_state = o.lex_state; m.external_lex_state = o.external_lex_state; }
        if (m.lex_state != NONE) {
            probe(l->lex_fn, m.lex_state, 0, true);
            if (accepted != NONE && accepted != 0) {
                unsigned t = 0;
                while (t < twin_count && twins[t] != m.lex_state) t++;
                if (t == 64) { fputs("too many empty tokens\n", stderr); return 1; }
                if (t == twin_count) twins[twin_count++] = m.lex_state;
                m.lex_state = lex + t;
            }
        }
        if (!l->external_token_count) m.external_lex_state = 0;
        if (m.external_lex_state > ext) ext = m.external_lex_state;
        if (m.reserved_word_set_id > words) words = m.reserved_word_set_id;
        u16(&modes, m.lex_state); u16(&modes, m.external_lex_state); u16(&modes, m.reserved_word_set_id);
    }
    ext = l->external_token_count ? ext + 1 : 0;
    uint32_t word_max = l->abi_version >= 15 ? NEW(l->max_reserved_word_set_size, 0) : 0;
    words = word_max ? words + 1 : 0;
    Dfa kw = dfa(l->keyword_lex_fn, kw_states);
    first_twin = lex;
    Dfa main_lex = dfa(l->lex_fn, lex + twin_count);

    put(&b, "BSTB", 4); u32(&b, 2);
    uint32_t head[] = {
        l->abi_version, l->symbol_count, l->alias_count, l->token_count, l->external_token_count, ext,
        l->state_count, l->large_state_count, l->field_count, l->production_id_count, l->max_alias_sequence_length,
        main_lex.states, main_lex.runs, main_lex.ranges, kw.states, kw.runs, kw.ranges,
        l->keyword_capture_token, words, word_max, entries, items, fields, small_len, large_words,
        l->primary_state_ids ? 1 : 0,
    };
    for (size_t i = 0; i < sizeof head / sizeof head[0]; i++) u32(&b, head[i]);
    str(&b, argv[1]);
    put(&b, large.b, large.n);
    for (uint32_t i = 0; i < small; i++) u32(&b, l->small_parse_table_map[i]);
    for (uint32_t i = 0; i < small_len; i++) u16(&b, l->small_parse_table[i]);
    for (uint32_t i = 0; i < names; i++) { TSSymbolMetadata m = l->symbol_metadata[i]; u8(&b, m.visible | m.named << 1 | m.supertype << 2); }
    for (uint32_t i = 0; i < names; i++) str(&b, l->symbol_names[i]);
    for (uint32_t i = 0; i <= l->field_count; i++) str(&b, l->field_count ? l->field_names[i] : 0);
    for (uint32_t i = 0; i < l->production_id_count; i++) { TSMapSlice m = {0}; if (l->field_count) m = l->field_map_slices[i]; u16(&b, m.index); u16(&b, m.length); }
    for (uint32_t i = 0; i < fields; i++) { TSFieldMapEntry f = l->field_map_entries[i]; u16(&b, f.field_id); u8(&b, f.child_index); u8(&b, f.inherited); }
    for (uint32_t i = 0; i < l->production_id_count * l->max_alias_sequence_length; i++) u16(&b, l->alias_sequences[i]);
    put(&b, modes.b, modes.n); put(&b, heads.b, heads.n); put(&b, acts.b, acts.n);
    put(&b, main_lex.out.b, main_lex.out.n); put(&b, kw.out.b, kw.out.n);
    for (uint32_t i = 0; i < l->external_token_count; i++) u16(&b, l->external_scanner.symbol_map[i]);
    for (uint32_t i = 0; i < ext * l->external_token_count; i++) u8(&b, l->external_scanner.states[i]);
    for (uint32_t i = 0; i < words * word_max; i++) u16(&b, NEW(l->reserved_words[i], 0));
    for (uint32_t i = 0; l->primary_state_ids && i < l->state_count; i++) u16(&b, l->primary_state_ids[i]);

    FILE *f = fopen(argv[2], "wb");
    if (!f || fwrite(b.b, 1, b.n, f) != b.n || fclose(f)) { perror(argv[2]); return 1; }
    printf("%s: %zu bytes, %u states, %u lexer states\n", argv[1], b.n, l->state_count, main_lex.states);
    return 0;
}
