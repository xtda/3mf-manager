#import "../Sources/Library.h"
#include "Trash.h"
int main(int argc,char **argv) { @autoreleasepool {
    NSUInteger skipped=0;
    NSArray *files=[ModelFile scan:[NSURL fileURLWithPath:@(argv[1])] skipped:&skipped];
    assert(files.count && !skipped);
    for (ModelFile *f in files) @autoreleasepool {
        NSDictionary *pic=[f preview:-1];
        BOOL mesh=(f.info[@"size"] && [f.info[@"size"] longLongValue]<2000000) ? [f mesh].count>0 : NO;
        NSLog(@"%@ plates=%@ cover=%lu mesh=%d",f.info[@"path"],pic[@"plates"],[pic[@"image"] length],mesh);
        assert(f.isCurrent && (pic.count || mesh));
        if ([pic[@"labels"] count]>1) assert([f preview:1].count);
    }
    checkTrash(); return 0;
} }
