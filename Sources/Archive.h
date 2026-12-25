// Public C ABI subset of macOS libarchive. The SDK ships the library without headers.
extern "C" {
struct archive;
struct archive_entry;
archive *archive_read_new(void);
int archive_read_support_format_zip(archive *);
int archive_read_open_fd(archive *, int, size_t);
int archive_read_next_header(archive *, archive_entry **);
const char *archive_entry_pathname(archive_entry *);
int64_t archive_entry_size(archive_entry *);
ssize_t archive_read_data(archive *, void *, size_t);
int archive_read_free(archive *);
}
