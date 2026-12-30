#ifndef CGUNZIP_H
#define CGUNZIP_H

/* Unpacks the gzip file at `source` into a new file at `destination`, checking
 * gzip's own checksum. Returns 0, or -1 on any failure; the destination may
 * then be incomplete and should be deleted. */
int cgunzip_file(const char *source, const char *destination);

#endif
