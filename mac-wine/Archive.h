#pragma once
#include <stdint.h>
#include <stddef.h>
// The macOS SDK exports libarchive but omits its headers.
struct archive;
struct archive_entry;
struct archive *archive_read_new(void);
int archive_read_support_format_zip(struct archive *);
int archive_read_open_filename(struct archive *, const char *, size_t);
int archive_read_next_header(struct archive *, struct archive_entry **);
const char *archive_entry_pathname(struct archive_entry *);
int64_t archive_entry_size(struct archive_entry *);
int archive_read_free(struct archive *);
long archive_read_data(struct archive *, void *, size_t);
const char *archive_entry_pathname_utf8(struct archive_entry *);
#include <xlocale.h>
static inline locale_t zip_locale(void) {
    return newlocale(LC_CTYPE_MASK, "en_US.UTF-8", NULL);
}
int archive_read_set_options(struct archive *, const char *);
