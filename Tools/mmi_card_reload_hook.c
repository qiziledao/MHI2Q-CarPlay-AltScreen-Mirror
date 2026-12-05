/*
 * LD_PRELOAD on-change reload for the AltScreen card configuration.
 *
 * The shipped libcarplay_altscreen.so caches card.conf on first use. Reloading
 * it on every monitor tick broke the second-screen startup, so this helper
 * calls the stock loader only when the card state files actually change.
 *
 * The library is loaded into the same stock process as libcarplay_altscreen.so.
 * The loader address is derived from the exported alt_oem_map_startup_ready
 * symbol (vaddr 0x3ed88); the alt_second_screen_load prologue is verified
 * before any call, so a different .so build is left untouched.
 *
 * /tmp/mmi-card-reload.log is the diagnostic surface used by the vehicle
 * checklist:
 *   guard_symbol_missing      helper not injected, or injected into the wrong
 *                             process (no alt_oem_map_startup_ready in scope)
 *   guard_prologue_mismatch   in-car libcarplay_altscreen.so does not match the
 *                             package this helper was built against
 *   ready                     symbol and prologue both checked out
 *   state_change              card files changed
 *   reload rc=0               stock loader called; the native side must then
 *                             log PHASE=PHONE_CARD_UI_REFRESH itself
 */

typedef unsigned int u32;
typedef unsigned long usize;

extern void *dlsym(void *handle, const char *name);
extern void *dlopen(const char *file, int mode);
extern void *fopen(const char *path, const char *mode);
extern char *fgets(char *s, int size, void *stream);
extern int fclose(void *stream);
extern int usleep(unsigned int usec);
extern int pthread_create(unsigned int *thread, const void *attr,
                          void *(*start_routine)(void *), void *arg);
extern int strcmp(const char *a, const char *b);
extern usize strlen(const char *s);
extern usize fwrite(const void *ptr, usize size, usize nmemb, void *stream);

#define RTLD_LAZY 1
#define RTLD_DEFAULT ((void *)0)

#define SYM_ALT_OEM_MAP_STARTUP_READY 0x3ed88u
#define OFF_ALT_SECOND_SCREEN_LOAD    0x4d894u
#define OFF_ALT_CARD_CFG              0x18cfacu
#define LOAD_PROLOGUE                 0xe3500000u

#define CARD_CONF    "/mnt/app/root/carplay-altscreen/state/card.conf"
#define CARD_ENABLED "/mnt/app/root/carplay-altscreen/state/card.enabled"
#define CARD_LAYOUT  "/mnt/app/root/carplay-altscreen/state/cluster-card-layout.txt"
#define RELOAD_LOG   "/tmp/mmi-card-reload.log"

#define GUARD_UNKNOWN  -1
#define GUARD_OK        0
#define GUARD_NO_SYMBOL 1
#define GUARD_BAD_PRO  2

typedef void (*alt_load_fn)(void *cfg);

static void append_file(char *buf, int cap, int *len, const char *path) {
    void *fp = fopen(path, "r");
    if (!fp) {
        if (*len < cap - 3) {
            buf[(*len)++] = '-';
            buf[(*len)++] = '\n';
            buf[*len] = 0;
        }
        return;
    }
    char line[128];
    while (fgets(line, sizeof(line), fp)) {
        int n = (int)strlen(line);
        if (*len + n >= cap - 1) break;
        int i;
        for (i = 0; i < n; i++) buf[(*len)++] = line[i];
        buf[*len] = 0;
    }
    fclose(fp);
    if (*len < cap - 3) {
        buf[(*len)++] = '\n';
        buf[*len] = 0;
    }
}

static int read_card_state(char *buf, int cap) {
    int len = 0;
    if (cap < 8) return 0;
    buf[0] = 0;
    append_file(buf, cap, &len, CARD_CONF);
    append_file(buf, cap, &len, CARD_ENABLED);
    append_file(buf, cap, &len, CARD_LAYOUT);
    return 1;
}

static void append_hex(char *line, int *n, unsigned long v) {
    int shift;
    for (shift = 28; shift >= 0; shift -= 4) {
        int d = (int)((v >> shift) & 0xf);
        line[(*n)++] = (char)(d < 10 ? '0' + d : 'a' + d - 10);
    }
}

/* One diagnostic line: "<text> a=<hex> b=<hex>". */
static void log_diag(const char *text, unsigned long a, unsigned long b) {
    void *fp = fopen(RELOAD_LOG, "a");
    char line[200];
    int n = 0;
    if (!fp) return;
    while (text[n] && n < 110) { line[n] = text[n]; n++; }
    line[n++] = ' '; line[n++] = 'a'; line[n++] = '=';
    append_hex(line, &n, a);
    line[n++] = ' '; line[n++] = 'b'; line[n++] = '=';
    append_hex(line, &n, b);
    line[n++] = '\n';
    fwrite(line, 1, (usize)n, fp);
    fclose(fp);
}

/* why: GUARD_OK / GUARD_NO_SYMBOL / GUARD_BAD_PRO */
static void *card_base(int *why) {
    *why = GUARD_NO_SYMBOL;
    void *sym = dlsym(RTLD_DEFAULT, "alt_oem_map_startup_ready");
    if (!sym) return 0;
    char *base = (char *)sym - SYM_ALT_OEM_MAP_STARTUP_READY;
    u32 got = *(volatile u32 *)(base + OFF_ALT_SECOND_SCREEN_LOAD);
    if (got != LOAD_PROLOGUE) {
        *why = GUARD_BAD_PRO;
        return (void *)got; /* reported as the "b=" value by the caller */
    }
    *why = GUARD_OK;
    return base;
}

static void *worker(void *arg) {
    char last[512];
    char now[512];
    int have = 0;
    int guard = GUARD_UNKNOWN;
    (void)arg;
    last[0] = 0;
    for (;;) {
        int why = GUARD_UNKNOWN;
        void *base = card_base(&why);
        if (why != guard) {
            guard = why;
            if (why == GUARD_OK)
                log_diag("ready symbol=ok prologue=ok", (unsigned long)base, 0);
            else if (why == GUARD_NO_SYMBOL)
                log_diag("guard_symbol_missing", 0, 0);
            else
                log_diag("guard_prologue_mismatch", (unsigned long)base, LOAD_PROLOGUE);
        }
        int changed = 0;
        if (read_card_state(now, sizeof(now))) {
            if (!have) {
                int i = 0;
                while (now[i] && i < (int)sizeof(last) - 1) {
                    last[i] = now[i];
                    i++;
                }
                last[i] = 0;
                have = 1;
            } else if (strcmp(last, now) != 0) {
                changed = 1;
                int i = 0;
                while (now[i] && i < (int)sizeof(last) - 1) {
                    last[i] = now[i];
                    i++;
                }
                last[i] = 0;
            }
        } else {
            have = 0;
        }
        if (changed) {
            log_diag("state_change", 0, 0);
            if (guard == GUARD_OK && base) {
                alt_load_fn load = (alt_load_fn)
                    ((char *)base + OFF_ALT_SECOND_SCREEN_LOAD);
                load((void *)((char *)base + OFF_ALT_CARD_CFG));
                log_diag("reload rc=0", (unsigned long)base, 0);
            } else {
                log_diag("reload skipped guard_failed", (unsigned long)guard, 0);
            }
        }
        usleep(300000);
    }
    return 0;
}

__attribute__((constructor)) static void card_reload_init(void) {
    unsigned int thread = 0;
    pthread_create(&thread, 0, worker, 0);
}
