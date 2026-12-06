/*
 * LD_PRELOAD offset for the custom RGI card.
 *
 * The glass renderer only reads its manifest at startup, so moving the card
 * normally means restarting it (visible flash). This hook instead shifts the
 * GL viewport every frame by the offset in /tmp/rgi-offset.state, so the menu
 * can move the card live.
 *
 * State file (plain text, re-read on every viewport call):
 *   dx=<pixels right>   dy=<pixels down>
 * Missing file or unparsable values mean zero offset.
 */

typedef int GLint;
typedef int GLsizei;

typedef void (*gl_viewport_fn)(GLint, GLint, GLsizei, GLsizei);

extern void *dlsym(void *handle, const char *name);
extern void *fopen(const char *path, const char *mode);
extern char *fgets(char *s, int size, void *stream);
extern int fclose(void *stream);

#define RTLD_NEXT ((void *)-1)
#define OFFSET_STATE "/tmp/rgi-offset.state"

static void *real_gl_viewport(void) {
    static void *fn;
    if (!fn) fn = dlsym(RTLD_NEXT, "glViewport");
    return fn;
}

static int read_offset(int *dx, int *dy) {
    void *fp;
    char line[64];
    int have = 0;
    *dx = 0;
    *dy = 0;
    fp = fopen(OFFSET_STATE, "r");
    if (!fp) return 0;
    while (fgets(line, sizeof(line), fp)) {
        int i = 0;
        int neg = 0;
        int val = 0;
        int is_dx = 0;
        int is_dy = 0;
        if (line[0] == 'd' && line[1] == 'x' && line[2] == '=') { is_dx = 1; i = 3; }
        else if (line[0] == 'd' && line[1] == 'y' && line[2] == '=') { is_dy = 1; i = 3; }
        else continue;
        if (line[i] == '-') { neg = 1; i++; }
        for (; line[i] >= '0' && line[i] <= '9'; i++) val = val * 10 + (line[i] - '0');
        if (neg) val = -val;
        if (is_dx) { *dx = val; have = 1; }
        else if (is_dy) { *dy = val; have = 1; }
    }
    fclose(fp);
    return have;
}

void glViewport(GLint x, GLint y, GLsizei w, GLsizei h) {
    gl_viewport_fn real = (gl_viewport_fn)real_gl_viewport();
    int dx, dy;
    if (read_offset(&dx, &dy)) {
        /* State uses screen coordinates (y down); GL's origin is bottom left. */
        x += dx;
        y -= dy;
    }
    if (real) real(x, y, w, h);
}
