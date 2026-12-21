#include "smc.h"
#include <IOKit/IOKitLib.h>
#include <string.h>
#include <math.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } SMCVers;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, mem; } SMCLimit;
typedef struct { uint32_t size; uint32_t type; uint8_t attr; } SMCInfo;
typedef struct {
    uint32_t key; SMCVers vers; SMCLimit limit; SMCInfo info;
    uint8_t result, status, data8; uint32_t data32; uint8_t bytes[32];
} SMCParam;

static io_connect_t conn = 0;

static uint32_t fcc(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) | ((uint32_t)(uint8_t)s[1] << 16) | ((uint32_t)(uint8_t)s[2] << 8) | (uint8_t)s[3];
}
static void unfcc(uint32_t v, char o[5]) { o[0]=v>>24; o[1]=v>>16; o[2]=v>>8; o[3]=v; o[4]=0; }

int onset_smc_open(void) {
    if (conn) return 0;
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!s) return -1;
    kern_return_t r = IOServiceOpen(s, mach_task_self(), 0, &conn);
    IOObjectRelease(s);
    return r == KERN_SUCCESS ? 0 : -2;
}
void onset_smc_close(void) { if (conn) IOServiceClose(conn); conn = 0; }

static int call(SMCParam *in, SMCParam *out) {
    size_t n = sizeof(SMCParam);
    memset(out, 0, n);
    if (!conn && onset_smc_open()) return -1;
    if (IOConnectCallStructMethod(conn, 2, in, sizeof *in, out, &n) != KERN_SUCCESS) return -2;
    return out->result ? out->result : 0;
}
static int keyinfo(uint32_t k, SMCInfo *i) {
    SMCParam in = {0}, out; in.key = k; in.data8 = 9;
    int r = call(&in, &out); if (!r) *i = out.info; return r;
}
static int rawread(uint32_t k, SMCInfo i, uint8_t b[32]) {
    SMCParam in = {0}, out; in.key = k; in.info.size = i.size; in.data8 = 5;
    int r = call(&in, &out); if (!r) memcpy(b, out.bytes, 32); return r;
}
int onset_smc_read(const char *key, double *v, char t[5]) {
    SMCInfo i; uint8_t b[32]; uint32_t k = fcc(key);
    int r = keyinfo(k, &i); if (r) return r;
    r = rawread(k, i, b); if (r) return r;
    char ty[5]; unfcc(i.type, ty); if (t) memcpy(t, ty, 5);
    if (!strcmp(ty, "flt ") && i.size == 4) { float f; memcpy(&f, b, 4); *v = f; }
    else if (!strncmp(ty, "sp", 2) && i.size == 2) {
        int frac = ty[3] >= 'a' ? ty[3]-'a'+10 : ty[3]-'0';
        *v = (double)(int16_t)((b[0] << 8) | b[1]) / (double)(1 << frac);
    } else if (!strncmp(ty, "fp", 2) && i.size == 2) {
        int frac = ty[3] >= 'a' ? ty[3]-'a'+10 : ty[3]-'0';
        *v = (double)((b[0] << 8) | b[1]) / (double)(1 << frac);
    } else if (!strncmp(ty, "ui", 2) || !strcmp(ty, "flag")) {
        uint32_t x = 0; for (uint32_t n = 0; n < i.size && n < 4; n++) x = (x << 8) | b[n]; *v = x;
    } else if (!strncmp(ty, "si", 2) && i.size == 1) *v = (int8_t)b[0];
    else if (!strncmp(ty, "si", 2) && i.size == 2) *v = (int16_t)((b[0] << 8) | b[1]);
    else return -10;
    return 0;
}
int onset_smc_count(void) { double v = 0; return onset_smc_read("#KEY", &v, 0) ? 0 : (int)v; }
int onset_smc_key_at(int idx, char o[5]) {
    SMCParam in = {0}, out; in.data8 = 8; in.data32 = (uint32_t)idx;
    int r = call(&in, &out); if (!r) unfcc(out.key, o); return r;
}
int onset_smc_write(const char *key, double v) {
    SMCInfo i; uint32_t k = fcc(key); int r = keyinfo(k, &i); if (r) return r;
    char ty[5]; unfcc(i.type, ty);
    SMCParam in = {0}, out; in.key = k; in.data8 = 6; in.info.size = i.size;
    if (!strcmp(ty, "flt ")) { float f = (float)v; memcpy(in.bytes, &f, 4); }
    else if (!strncmp(ty, "fp", 2)) {
        int frac = ty[3] >= 'a' ? ty[3]-'a'+10 : ty[3]-'0';
        uint16_t x = (uint16_t)lround(v * (1 << frac)); in.bytes[0] = x >> 8; in.bytes[1] = x;
    } else if (!strncmp(ty, "ui", 2)) {
        uint32_t x = (uint32_t)v; for (uint32_t n = 0; n < i.size; n++) in.bytes[n] = x >> (8 * (i.size - 1 - n));
    } else return -10;
    return call(&in, &out);
}
