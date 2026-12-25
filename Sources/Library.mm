#import "Library.h"
#include "Archive.h"
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <memory>
#include <functional>
#import <ImageIO/ImageIO.h>

NSData *renderData(NSDictionary<NSString *, NSData *> *parts);

namespace {
struct Zip {
    int fd;
    archive *reader;
    Zip(int file) : fd(file), reader(archive_read_new()) {}
    ~Zip() { archive_read_free(reader); if (fd >= 0) close(fd); }
    void visit(std::function<bool(NSString *,NSUInteger)> visitor) {
        if (fd < 0 || archive_read_support_format_zip(reader) ||
            archive_read_open_fd(reader,fd,65536)) return;
        archive_entry *entry = nullptr;
        for (int i=0; i<20000 && archive_read_next_header(reader,&entry)==0; i++) {
            const char *path = archive_entry_pathname(entry);
            int64_t n = archive_entry_size(entry);
            if (!path || n <= 0) continue;
            NSString *name = [NSString stringWithUTF8String:path].lowercaseString;
            if ([name hasPrefix:@"/"]) name = [name substringFromIndex:1];
            if (name && !visitor(name,n)) break;
        }
    }
    NSData *read(NSUInteger n) {
        NSMutableData *data = [NSMutableData dataWithLength:n];
        auto bytes = (char *)data.mutableBytes;
        for (size_t pos=0; pos<n; ) {
            auto got = archive_read_data(reader,bytes+pos,n-pos);
            if (got <= 0) return nil;
            pos += got;
        }
        return data;
    }
};
NSString *thumbnail(NSData *input, int size) {
    if (!input) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)input,nullptr);
    if (!source) return nil;
    NSDictionary *settings = @{(id)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
        (id)kCGImageSourceCreateThumbnailWithTransform:@YES,
        (id)kCGImageSourceThumbnailMaxPixelSize:@(size)};
    CGImageRef img = CGImageSourceCreateThumbnailAtIndex(source,0,(__bridge CFDictionaryRef)settings);
    CFRelease(source);
    if (!img) return nil;
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithCGImage:img];
    CGImageRelease(img);
    NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [@"data:image/png;base64," stringByAppendingString:[png base64EncodedStringWithOptions:0]];
}
bool same(const struct stat &a, const struct stat &b) {
    return S_ISREG(b.st_mode) && a.st_dev == b.st_dev && a.st_ino == b.st_ino &&
        a.st_size == b.st_size && a.st_mtime == b.st_mtime && a.st_mtimespec.tv_nsec == b.st_mtimespec.tv_nsec &&
        a.st_ctime == b.st_ctime && a.st_ctimespec.tv_nsec == b.st_ctimespec.tv_nsec;
}
}

@implementation ModelFile {
    struct stat _snapshot;
    NSURL *_folder;
}
+ (NSArray<ModelFile *> *)scan:(NSURL *)folder skipped:(NSUInteger *)errors {
    NSMutableArray *files = [NSMutableArray array];
    char canonical[PATH_MAX];
    if (!realpath(folder.fileSystemRepresentation,canonical)) { (*errors)++; return files; }
    folder = [NSURL fileURLWithFileSystemRepresentation:canonical isDirectory:YES relativeToURL:nil];
    struct stat root;
    if (stat(folder.fileSystemRepresentation,&root) || !S_ISDIR(root.st_mode)) {
        (*errors)++;
        return files;
    }
    auto enumerator = [NSFileManager.defaultManager enumeratorAtURL:folder
        includingPropertiesForKeys:@[NSURLIsDirectoryKey,NSURLIsSymbolicLinkKey]
        options:NSDirectoryEnumerationSkipsHiddenFiles|NSDirectoryEnumerationSkipsPackageDescendants
        errorHandler:^BOOL(NSURL *url, NSError *error) { (*errors)++; return YES; }];
    if (!enumerator) (*errors)++;
    for (NSURL *url in enumerator) @autoreleasepool {
        struct stat s;
        if (lstat(url.fileSystemRepresentation,&s)) { (*errors)++; continue; }
        if (s.st_dev != root.st_dev || S_ISLNK(s.st_mode)) {
            if (S_ISDIR(s.st_mode)) [enumerator skipDescendants];
            continue;
        }
        if (!S_ISREG(s.st_mode) || ![url.pathExtension.lowercaseString isEqual:@"3mf"]) continue;
        ModelFile *f = [ModelFile new];
        f->_url = url;
        f->_folder = folder;
        f->_snapshot = s;
        f->_identifier = NSUUID.UUID.UUIDString;
        NSString *relative = [url.path substringFromIndex:folder.path.length];
        if ([relative hasPrefix:@"/"]) relative = [relative substringFromIndex:1];
        f->_info = @{@"id":f.identifier, @"path":relative, @"name":url.lastPathComponent,
            @"size":@(s.st_size), @"modified":@(s.st_mtime * 1000LL)};
        [files addObject:f];
    }
    return files;
}
- (BOOL)isCurrent {
    struct stat s;
    char resolved[PATH_MAX];
    if (!realpath(_url.fileSystemRepresentation,resolved)) return NO;
    NSString *path = [NSFileManager.defaultManager stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
    NSString *prefix = [_folder.path isEqual:@"/"] ? @"/" : [_folder.path stringByAppendingString:@"/"];
    return [path hasPrefix:prefix] && [path isEqual:_url.path] &&
        !lstat(_url.fileSystemRepresentation,&s) && same(_snapshot,s);
}
- (int)openVerified {
    if (!self.isCurrent) return -1;
    int fd = open(_url.fileSystemRepresentation,O_RDONLY|O_CLOEXEC|O_NOFOLLOW|O_NONBLOCK);
    struct stat s;
    if (fd >= 0 && (fstat(fd,&s) || !same(_snapshot,s))) { close(fd); return -1; }
    return fd;
}
- (BOOL)trash:(NSError **)error {
    if (!self.isCurrent) {
        if (error) *error = [NSError errorWithDomain:@"3MF" code:1 userInfo:
            @{NSLocalizedDescriptionKey:@"File moved or changed. Refresh the folder and try again."}];
        return NO;
    }
    return [NSFileManager.defaultManager trashItemAtURL:_url resultingItemURL:nil error:error];
}
- (NSDictionary *)preview:(int)index {
    NSMutableArray<NSString *> *plates = [NSMutableArray array];
    NSMutableArray<NSString *> *covers = [NSMutableArray array];
    NSMutableArray<NSString *> *other = [NSMutableArray array];
    static NSRegularExpression *plateRE = [NSRegularExpression regularExpressionWithPattern:
        @"(^|/)plate_[0-9]+\\.(png|jpe?g)$" options:0 error:nil];
    Zip list([self openVerified]);
    list.visit([&](NSString *name, NSUInteger n) {
        if (n > 24*1024*1024 || ![@[@"png",@"jpg",@"jpeg"] containsObject:name.pathExtension]) return true;
        NSString *base = name.lastPathComponent;
        if ([plateRE firstMatchInString:name options:0 range:NSMakeRange(0,name.length)])
            [plates addObject:name];
        else if ([base hasPrefix:@"thumbnail"] || [base hasPrefix:@"cover"] || [base hasPrefix:@"preview"])
            [covers addObject:name];
        else if ([base hasPrefix:@"plate_"] || [base hasPrefix:@"top_"]) [other addObject:name];
        return true;
    });
    [plates sortUsingSelector:@selector(localizedStandardCompare:)];
    NSArray *order = @[@"thumbnail_middle",@"thumbnail",@"thumbnail_3mf",@"cover",@"preview",@"thumbnail_small"];
    [covers sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [@([order indexOfObject:a.lastPathComponent.stringByDeletingPathExtension])
          compare:@([order indexOfObject:b.lastPathComponent.stringByDeletingPathExtension])];
    }];
    NSMutableArray *names = [NSMutableArray array], *labels = [NSMutableArray array];
    if (covers.count) { [names addObject:covers.firstObject]; [labels addObject:@"Cover"]; }
    for (NSString *p in plates) {
        [names addObject:p];
        [labels addObject:[@"Plate " stringByAppendingString:
            [p.lastPathComponent.stringByDeletingPathExtension componentsSeparatedByString:@"_"].lastObject]];
    }
    if (!names.count && other.count) { [names addObject:other.firstObject]; [labels addObject:@"Preview"]; }
    int start = MAX(index,0);
    for (int i=start; i<MIN((int)names.count,start+(start==0?3:1)); i++) {
        Zip zip([self openVerified]);
        NSString *image = nil;
        zip.visit([&](NSString *name, NSUInteger n) {
            if (![name isEqual:names[i]] || n > 24*1024*1024) return true;
            image = thumbnail(zip.read(n),index<0 ? 480 : 1800);
            return false;
        });
        if (image) return @{@"image":image,@"labels":labels,@"index":@(i),@"plates":@(plates.count)};
    }
    return @{};
}
- (NSDictionary *)mesh {
    NSMutableDictionary *parts = [NSMutableDictionary dictionary];
    Zip zip([self openVerified]);
    NSUInteger budget = 160*1024*1024;
    zip.visit([&](NSString *name, NSUInteger n) {
        if (![name.pathExtension isEqual:@"model"]) return true;
        if (n>budget || parts.count>=512) { [parts removeAllObjects]; return false; }
        budget -= n;
        parts[name] = zip.read(n);
        return true;
    });
    NSData *data = renderData(parts);
    return data ? @{@"data":[data base64EncodedStringWithOptions:0]} : @{};
}
@end
