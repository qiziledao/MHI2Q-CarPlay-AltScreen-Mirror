/*
 * LD_PRELOAD glViewport hook for MMI Mirror live zoom.
 *
 * The renderer takes its four profile scales at startup. This hook leaves the
 * renderer untouched and instead scales the GL viewport every frame from
 * /tmp/mmi-mirror-zoom.state, so wheel zoom is live and never restarts the
 * renderer. Built freestanding for QNX ARM with clang/lld (no QNX SDP).
 */

typedef int GLint;
typedef int GLsizei;
typedef void (*gl_viewport_fn)(GLint, GLint, GLsizei, GLsizei);

extern void *dlopen(const char *file, int mode);
extern void *dlsym(void *handle, const char *name);
extern void *fopen(const char *path, const char *mode);
extern char *fgets(char *s, int size, void *stream);
extern int fclose(void *stream);
extern double atof(const char *s);

#define RTLD_LAZY 1
#define ZOOM_MIN 0.10f
#define ZOOM_MAX 1.50f
#define ZOOM_DEFAULT 0.65f

static gl_viewport_fn real_glViewport = 0;

static float read_zoom(void) {
    void *fp = fopen("/tmp/mmi-mirror-zoom.state", "r");
    if (!fp) return ZOOM_DEFAULT;

    char line[64];
    float z = ZOOM_DEFAULT;
    while (fgets(line, sizeof(line), fp)) {
        if (line[0] == 's' && line[1] == 'c' && line[2] == 'a' &&
            line[3] == 'l' && line[4] == 'e' && line[5] == '=') {
            z = (float)atof(line + 6);
            break;
        }
    }
    fclose(fp);

    if (z < ZOOM_MIN) z = ZOOM_MIN;
    if (z > ZOOM_MAX) z = ZOOM_MAX;
    return z;
}

void glViewport(GLint x, GLint y, GLsizei width, GLsizei height) {
    if (!real_glViewport) {
        void *handle = dlopen("libGLESv2.so.1", RTLD_LAZY);
        if (handle) real_glViewport = (gl_viewport_fn)dlsym(handle, "glViewport");
    }
    if (!real_glViewport) return;

    float z = read_zoom();
    if (z > 1.001f || z < 0.999f) {
        int nw = (int)((float)width * z + 0.5f);
        int nh = (int)((float)height * z + 0.5f);
        if (nw < 1) nw = 1;
        if (nh < 1) nh = 1;
        real_glViewport(x - (nw - width) / 2,
                        y - (nh - height) / 2,
                        nw, nh);
        return;
    }
    real_glViewport(x, y, width, height);
}
