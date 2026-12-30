#include "cgunzip.h"

#include <stdio.h>
#include <zlib.h>

int cgunzip_file(const char *source, const char *destination) {
    gzFile in = gzopen(source, "rb");
    if (in == NULL) return -1;
    /* gzread passes a file that is not gzip through unchanged; refuse it. */
    if (gzdirect(in)) {
        gzclose(in);
        return -1;
    }
    FILE *out = fopen(destination, "wb");
    if (out == NULL) {
        gzclose(in);
        return -1;
    }

    static const unsigned chunk = 1 << 16;
    unsigned char buffer[1 << 16];
    int failed = 0;
    int n;
    while ((n = gzread(in, buffer, chunk)) > 0) {
        if (fwrite(buffer, 1, (size_t)n, out) != (size_t)n) {
            failed = 1;
            break;
        }
    }
    if (n < 0) failed = 1;
    /* A truncated file ends as a normal read; only gzclose reports it. */
    if (gzclose(in) != Z_OK) failed = 1;
    if (fclose(out) != 0) failed = 1;
    return failed ? -1 : 0;
}
